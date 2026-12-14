#!/usr/bin/env python3

r"""
Helpers for the Intel platform feature tests that are easier to write in
Python than in Robot Framework.
"""

import gzip
import io
import json
import lzma
import socket
import struct
import zipfile
import zlib

import requests
import urllib3

urllib3.disable_warnings(urllib3.exceptions.InsecureRequestWarning)


def rfb_handshake(host, port=5900, timeout=10):
    r"""
    Run the RFB (VNC) handshake with the BMC KVM server and return the
    server version, its security types and, when it offers no
    authentication, the frame buffer size from ServerInit.

    Description of argument(s):
    host     The BMC host name or IP address.
    port     The KVM (VNC) TCP port.
    timeout  The socket timeout in seconds.
    """

    result = {}
    with socket.create_connection((host, int(port)), timeout=float(timeout)) as s:
        result["version"] = _recv_exact(s, 12).decode().strip()
        s.sendall(b"RFB 003.008\n")
        count = _recv_exact(s, 1)[0]
        if count == 0:
            length = struct.unpack(">I", _recv_exact(s, 4))[0]
            raise AssertionError(
                "KVM server refused the connection: "
                + _recv_exact(s, length).decode(errors="replace")
            )
        result["security_types"] = list(_recv_exact(s, count))
        if 1 not in result["security_types"]:
            return result

        # Security type 1 is "None": select it and read the result.
        s.sendall(bytes([1]))
        if struct.unpack(">I", _recv_exact(s, 4))[0] != 0:
            raise AssertionError("KVM server rejected security type None")
        # ClientInit with the shared flag set, then read ServerInit.
        s.sendall(bytes([1]))
        width, height = struct.unpack(">HH", _recv_exact(s, 4))
        _recv_exact(s, 16)  # Pixel format.
        name_length = struct.unpack(">I", _recv_exact(s, 4))[0]
        result["width"] = width
        result["height"] = height
        result["name"] = _recv_exact(s, name_length).decode(errors="replace")
    return result


def _recv_exact(sock, length):
    data = b""
    while len(data) < length:
        chunk = sock.recv(length - len(data))
        if not chunk:
            raise AssertionError("Connection closed by the KVM server")
        data += chunk
    return data


def download_crashdump(url, username, password, timeout=120):
    r"""
    Download a crashdump log, decompress it if needed and return the
    parsed JSON document.

    Description of argument(s):
    url       The full crashdump AdditionalDataURI, including https://host.
    username  The BMC user name.
    password  The BMC password.
    timeout   The request timeout in seconds.
    """

    response = requests.get(
        url, auth=(username, password), verify=False, timeout=float(timeout)
    )
    response.raise_for_status()
    data = _decompress(response.content)
    try:
        return json.loads(data)
    except ValueError as e:
        raise AssertionError(
            "Crashdump is not JSON after decompression (first bytes %s): %s"
            % (data[:8].hex(), e)
        )


def _decompress(data):
    if data[:2] == b"\x1f\x8b":
        return gzip.decompress(data)
    if data[:4] == b"PK\x03\x04":
        with zipfile.ZipFile(io.BytesIO(data)) as archive:
            return archive.read(archive.namelist()[0])
    if data[:6] == b"\xfd7zXZ\x00":
        return lzma.decompress(data)
    for wbits in (zlib.MAX_WBITS, -zlib.MAX_WBITS):
        try:
            return zlib.decompress(data, wbits)
        except zlib.error:
            pass
    return data


def parse_ipmi_dbus_response(output):
    r"""
    Parse the busctl output of xyz.openbmc_project.Ipmi.Server.execute,
    e.g. "(yyyyay) 7 0 1 0 15 32 1 ...", and return a dictionary with the
    netfn, lun, cmd, completion code and data bytes.

    Description of argument(s):
    output  The busctl call output.
    """

    fields = output.split()
    if not fields or fields[0] != "(yyyyay)":
        raise AssertionError("Unexpected IPMI D-Bus response: %s" % output)
    values = [int(x) for x in fields[1:]]
    netfn, lun, cmd, cc, count = values[:5]
    return {
        "netfn": netfn,
        "lun": lun,
        "cmd": cmd,
        "cc": cc,
        "data": values[5 : 5 + count],
    }


def decode_spdm_versions(response):
    r"""
    Decode an SPDM VERSION response (DSP0274) received over MCTP and return
    the supported versions as "major.minor" strings.

    Description of argument(s):
    response  The MCTP payload bytes: message type 5, then the SPDM message.
    """

    response = [int(x) for x in response]
    if len(response) < 7 or response[0] != 5 or response[2] != 0x04:
        raise AssertionError("Not an SPDM VERSION response: %s" % response)
    count = response[6]
    versions = []
    for i in range(count):
        low, high = response[7 + 2 * i], response[8 + 2 * i]
        entry = (high << 8) | low
        versions.append("%d.%d" % (entry >> 12, (entry >> 8) & 0xF))
    return versions
