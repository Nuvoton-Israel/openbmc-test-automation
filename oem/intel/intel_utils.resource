*** Settings ***
Documentation    Keywords for Intel platform feature tests (PECI, MCTP, I3C).
...              The tests run the BMC side tools over SSH, so they need
...              OPENBMC_HOST, OPENBMC_USERNAME and OPENBMC_PASSWORD.

Resource         ../../lib/resource.robot
Library          String
Library          Collections
Library          intel_lib.py

*** Variables ***

${MCTP_OBJECT_PATH}      /xyz/openbmc_project/mctp
${MCTP_BASE_INTERFACE}   xyz.openbmc_project.MCTP.Base
${MCTP_TIMEOUT_MS}       2000

# MCTP message type codes (DSP0239) and the matching property names of
# the xyz.openbmc_project.MCTP.SupportedMessageTypes interface.
&{MCTP_MESSAGE_TYPES}    MctpControl=0  PLDM=1  NCSI=2  Ethernet=3
...                      NVMeMgmtMsg=4  SPDM=5  SECUREDMSG=6  VDPCI=126  VDIANA=127

*** Keywords ***

Get DBus Property
    [Documentation]  Return the value of a D-Bus property read with busctl.
    [Arguments]  ${service}  ${path}  ${interface}  ${property}

    # Description of argument(s):
    # service    The D-Bus service name.
    # path       The D-Bus object path.
    # interface  The D-Bus interface name.
    # property   The property name.

    ${stdout}  ${stderr}  ${rc}=  BMC Execute Command
    ...  busctl get-property ${service} ${path} ${interface} ${property}
    # busctl prints the signature first, e.g. 's "value"' or 'y 9'.
    ${value}=  Evaluate  $stdout.strip().split(' ', 1)[1].strip('"')
    RETURN  ${value}


Get MCTP Endpoint EIDs
    [Documentation]  Return the EIDs of the endpoints found by an MCTP binding.
    [Arguments]  ${service}

    # Description of argument(s):
    # service  The MCTP binding D-Bus service name.

    ${stdout}  ${stderr}  ${rc}=  BMC Execute Command
    ...  busctl tree --list ${service} | sed -n 's#^${MCTP_OBJECT_PATH}/device/##p'
    @{eids}=  Split To Lines  ${stdout}
    RETURN  ${eids}


MCTP Send Receive
    [Documentation]  Send an MCTP message to an endpoint and return the
    ...              response bytes as a list of integers.
    [Arguments]  ${service}  ${eid}  @{payload}

    # Description of argument(s):
    # service  The MCTP binding D-Bus service name.
    # eid      The destination endpoint ID.
    # payload  The message bytes, starting with the message type.

    ${length}=  Get Length  ${payload}
    ${bytes}=  Catenate  @{payload}
    ${stdout}  ${stderr}  ${rc}=  BMC Execute Command
    ...  busctl call ${service} ${MCTP_OBJECT_PATH} ${MCTP_BASE_INTERFACE} SendReceiveMctpMessagePayload yayq ${eid} ${length} ${bytes} ${MCTP_TIMEOUT_MS}
    # The output is 'ay <count> <byte> <byte> ...'.
    @{fields}=  Split String  ${stdout}
    @{response}=  Evaluate  [int(x) for x in $fields[2:]]
    RETURN  ${response}


MCTP Control Request
    [Documentation]  Send an MCTP control command and return the response
    ...              bytes after checking that the completion code is success.
    [Arguments]  ${service}  ${eid}  ${command}  @{data}

    # Description of argument(s):
    # service  The MCTP binding D-Bus service name.
    # eid      The destination endpoint ID.
    # command  The MCTP control command code (DSP0236 table 12).
    # data     Optional request data bytes.

    # Byte 0 is message type 0 (MCTP control), byte 1 sets the Rq bit.
    ${response}=  MCTP Send Receive  ${service}  ${eid}  0x00  0x80  ${command}  @{data}
    ${length}=  Get Length  ${response}
    Should Be True  ${length} >= 4
    ...  msg=EID ${eid}: short response to control command ${command}: ${response}
    Should Be Equal As Integers  ${response}[2]  ${command}
    Should Be Equal As Integers  ${response}[3]  0
    ...  msg=EID ${eid}: control command ${command} completion code ${response}[3]
    RETURN  ${response}


PECI Command
    [Documentation]  Run peci_cmds on a PECI interface and return its output.
    [Arguments]  ${device}  ${arguments}

    # Description of argument(s):
    # device     The PECI device node, e.g. /dev/peci-0.
    # arguments  The peci_cmds options and command, e.g. "-a 0x30 GetTemp".

    # peci_cmds always exits with 0, so callers must check the output.
    ${stdout}  ${stderr}  ${rc}=  BMC Execute Command  peci_cmds -d ${device} ${arguments}
    RETURN  ${stdout.strip()}


Read CPU ID Over PECI
    [Documentation]  Read the CPUID through RdPkgConfig index 0 and return it.
    [Arguments]  ${device}  ${address}=0x30

    # Description of argument(s):
    # device   The PECI device node.
    # address  The PECI client address of the CPU.

    ${output}=  PECI Command  ${device}  -a ${address} RdPkgConfig 0 0
    # A good response is "cc:0x40 0xa06d1"; 0x40 is the PECI success code.
    Should Contain  ${output}  cc:0x40
    ...  msg=${device} address ${address}: RdPkgConfig failed: ${output}
    ${cpu_id}=  Evaluate  $output.split()[-1].lower()
    RETURN  ${cpu_id}


Read CPU Temperature Over PECI
    [Documentation]  Return the GetTemp margin to TjMax in degrees C.
    [Arguments]  ${device}  ${address}=0x30

    # Description of argument(s):
    # device   The PECI device node.
    # address  The PECI client address of the CPU.

    ${output}=  PECI Command  ${device}  -a ${address} GetTemp
    # A good response is "ecf5h (-76.17C)".
    ${match}=  Get Regexp Matches  ${output}  \\(([-0-9.]+)C\\)  1
    Should Not Be Empty  ${match}  msg=${device}: GetTemp failed: ${output}
    ${temperature}=  Convert To Number  ${match}[0]
    RETURN  ${temperature}


Execute IPMI Command In Band
    [Documentation]  Send an IPMI request to the BMC IPMI daemon over D-Bus
    ...              and return the response as a dictionary with the
    ...              completion code (cc) and the data bytes (data). This
    ...              reaches the same command handlers as IPMI over LAN or
    ...              KCS, without needing network access to UDP port 623.
    [Arguments]  ${netfn}  ${cmd}  @{data}

    # Description of argument(s):
    # netfn  The IPMI network function.
    # cmd    The IPMI command.
    # data   The request data bytes.

    ${length}=  Get Length  ${data}
    ${bytes}=  Catenate  @{data}
    ${stdout}  ${stderr}  ${rc}=  BMC Execute Command
    ...  busctl call xyz.openbmc_project.Ipmi.Host /xyz/openbmc_project/Ipmi xyz.openbmc_project.Ipmi.Server execute yyyaya{sv} ${netfn} 0 ${cmd} ${length} ${bytes} 0
    ${response}=  Parse IPMI DBus Response  ${stdout.strip()}
    RETURN  ${response}


IPMI Command Should Succeed
    [Documentation]  Send an IPMI request in band, check the completion code
    ...              is 0 and return the response data bytes.
    [Arguments]  ${netfn}  ${cmd}  @{data}

    # Description of argument(s):
    # netfn  The IPMI network function.
    # cmd    The IPMI command.
    # data   The request data bytes.

    ${response}=  Execute IPMI Command In Band  ${netfn}  ${cmd}  @{data}
    Should Be Equal As Integers  ${response}[cc]  0
    ...  msg=IPMI netfn ${netfn} cmd ${cmd} completion code ${response}[cc]
    RETURN  ${response}[data]
