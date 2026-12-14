*** Settings ***
Documentation    Verify SPDM (DSP0274, device security and attestation)
...              between the BMC and the host CPU over MCTP over I3C. The
...              BMC finds the endpoints that support SPDM and runs the first
...              steps of the SPDM connection: GET_VERSION and
...              GET_CAPABILITIES.
...
...              Requirements: the host is powered on.

Resource         intel_utils.resource
Resource         ../../lib/openbmc_ffdc.robot

Suite Setup      Suite Setup Execution
Test Teardown    FFDC On Test Case Fail

Test Tags        Intel_SPDM

*** Variables ***

# The MCTP bindings to search for SPDM endpoints.
@{SPDM_MCTP_SERVICES}    xyz.openbmc_project.MCTP_I3C_MNG_CPU1
${MCTP_TYPE_SPDM}        0x05
${SPDM_VERSION_10}       0x10
${SPDM_GET_VERSION}      0x84
${SPDM_VERSION}          0x04
${SPDM_GET_CAPS}         0xe1
${SPDM_CAPABILITIES}     0x61
${SPDM_ERROR}            0x7f
${SPDM_ERROR_BUSY}       0x03
${SPDM_RETRIES}          5

# SPDM endpoints: the binding service and the EID, alternating.
@{SPDM_EIDS}

*** Test Cases ***

Verify SPDM Endpoints Are Discovered Over MCTP
    [Documentation]  Verify at least one MCTP endpoint supports SPDM.
    [Tags]  Verify_SPDM_Endpoints_Are_Discovered_Over_MCTP

    Log  SPDM endpoints: ${SPDM_EIDS}
    Should Not Be Empty  ${SPDM_EIDS}  msg=No MCTP endpoint supports SPDM


Verify SPDM Get Version
    [Documentation]  Send GET_VERSION to each SPDM endpoint and verify it
    ...              supports SPDM 1.x.
    [Tags]  Verify_SPDM_Get_Version

    Should Not Be Empty  ${SPDM_EIDS}  msg=No MCTP endpoint supports SPDM
    FOR  ${service}  ${eid}  IN  @{SPDM_EIDS}
        ${response}=  SPDM Request  ${service}  ${eid}  ${SPDM_GET_VERSION}
        Should Be Equal As Integers  ${response}[2]  ${SPDM_VERSION}
        ${versions}=  Decode SPDM Versions  ${response}
        Log  EID ${eid} supports SPDM ${versions}
        ${majors}=  Evaluate  [v.split('.')[0] for v in $versions]
        Should Contain  ${majors}  1  msg=EID ${eid} does not support SPDM 1.x
    END


Verify SPDM Get Capabilities
    [Documentation]  Send GET_CAPABILITIES to each SPDM endpoint and verify it
    ...              supports certificates and measurements, which device
    ...              attestation needs.
    [Tags]  Verify_SPDM_Get_Capabilities

    Should Not Be Empty  ${SPDM_EIDS}  msg=No MCTP endpoint supports SPDM
    FOR  ${service}  ${eid}  IN  @{SPDM_EIDS}
        # GET_CAPABILITIES must follow GET_VERSION in an SPDM connection.
        SPDM Request  ${service}  ${eid}  ${SPDM_GET_VERSION}
        ${response}=  SPDM Request  ${service}  ${eid}  ${SPDM_GET_CAPS}
        Should Be Equal As Integers  ${response}[2]  ${SPDM_CAPABILITIES}
        # The capability flags are bytes 8-11 of the SPDM message, which
        # follows the 1 byte MCTP message type.
        ${flags}=  Evaluate
        ...  $response[9] | ($response[10] << 8) | ($response[11] << 16) | ($response[12] << 24)
        ${cert}=  Evaluate  bool(${flags} & 0x2)
        ${meas}=  Evaluate  (${flags} >> 3) & 0x3
        ${flags_hex}=  Evaluate  hex(${flags})
        Log  EID ${eid}: capability flags ${flags_hex}, CERT_CAP=${cert}, MEAS_CAP=${meas}
        Should Be True  ${cert}  msg=EID ${eid} does not support certificates
        Should Be True  ${meas} > 0  msg=EID ${eid} does not support measurements
    END

*** Keywords ***

Suite Setup Execution
    [Documentation]  Find the MCTP endpoints that support SPDM.

    @{spdm_eids}=  Create List
    FOR  ${service}  IN  @{SPDM_MCTP_SERVICES}
        @{eids}=  Get MCTP Endpoint EIDs  ${service}
        FOR  ${eid}  IN  @{eids}
            ${spdm}=  Get DBus Property  ${service}  ${MCTP_OBJECT_PATH}/device/${eid}
            ...  xyz.openbmc_project.MCTP.SupportedMessageTypes  SPDM
            IF  '${spdm}' == 'true'  Append To List  ${spdm_eids}  ${service}  ${eid}
        END
    END
    Set Suite Variable  @{SPDM_EIDS}  @{spdm_eids}


SPDM Request
    [Documentation]  Send an SPDM 1.0 request with no parameters and return
    ...              the response. Retry while the endpoint answers Busy.
    [Arguments]  ${service}  ${eid}  ${code}

    # Description of argument(s):
    # service  The MCTP binding D-Bus service name.
    # eid      The destination endpoint ID.
    # code     The SPDM request code.

    FOR  ${attempt}  IN RANGE  ${SPDM_RETRIES}
        ${response}=  MCTP Send Receive  ${service}  ${eid}
        ...  ${MCTP_TYPE_SPDM}  ${SPDM_VERSION_10}  ${code}  0x00  0x00
        ${busy}=  Evaluate  len($response) > 3 and $response[2] == ${SPDM_ERROR} and $response[3] == ${SPDM_ERROR_BUSY}
        IF  not ${busy}  BREAK
        Sleep  1s
    END
    Should Not Be Equal As Integers  ${response}[2]  ${SPDM_ERROR}
    ...  msg=EID ${eid}: SPDM request ${code} returned error ${response}
    RETURN  ${response}
