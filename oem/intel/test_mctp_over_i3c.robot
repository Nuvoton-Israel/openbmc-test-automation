*** Settings ***
Documentation    Verify MCTP over I3C between the BMC and the host CPU.
...              The BMC discovers the CPU MCTP endpoints on the I3C bus and
...              these tests send MCTP control messages (DSP0236) to every
...              endpoint, so they check real traffic and not only the
...              service state.
...
...              Requirements: the host is powered on.

Resource         intel_utils.resource
Resource         ../../lib/openbmc_ffdc.robot

Suite Setup      Suite Setup Execution
Test Teardown    FFDC On Test Case Fail

Test Tags        Intel_MCTP_Over_I3C

*** Variables ***

${MCTP_I3C_SERVICE}          xyz.openbmc_project.MCTP_I3C_MNG_CPU1
${MCTP_I3C_MIN_ENDPOINTS}    1
${MCTP_STRESS_LOOPS}         100

# MCTP control command codes (DSP0236).
${CMD_GET_ENDPOINT_ID}             0x02
${CMD_GET_VERSION_SUPPORT}         0x04
${CMD_GET_MESSAGE_TYPE_SUPPORT}    0x05

@{MCTP_I3C_EIDS}

*** Test Cases ***

Verify MCTP Over I3C Service Is Running Without Restarts
    [Documentation]  Verify the MCTP over I3C daemon is active, has not
    ...              restarted and has not left a core dump.
    [Tags]  Verify_MCTP_Over_I3C_Service_Is_Running_Without_Restarts

    ${binding}=  Evaluate  $MCTP_I3C_SERVICE.split('.')[-1]
    ${stdout}  ${stderr}  ${rc}=  BMC Execute Command
    ...  systemctl list-units --plain --no-legend 'xyz.openbmc_project.mctpd@*' | awk '{print $1}' | grep '${binding}.service$'
    ${unit}=  Set Variable  ${stdout.strip()}
    ${stdout}  ${stderr}  ${rc}=  BMC Execute Command
    ...  systemctl show -p ActiveState -p NRestarts ${unit}
    Log  ${unit}: ${stdout}
    Should Contain  ${stdout}  ActiveState=active
    Should Contain  ${stdout}  NRestarts=0
    ${stdout}  ${stderr}  ${rc}=  BMC Execute Command
    ...  ls /var/lib/systemd/coredump 2>/dev/null | grep -c mctp  ignore_err=1
    Should Be Equal As Integers  ${stdout.strip()}  0  msg=mctpd core dumps found


Verify MCTP Over I3C Binding Properties
    [Documentation]  Verify the binding uses I3C, has an EID and reports
    ...              that the bus owner discovered it.
    [Tags]  Verify_MCTP_Over_I3C_Binding_Properties

    ${binding_id}=  Get DBus Property  ${MCTP_I3C_SERVICE}  ${MCTP_OBJECT_PATH}
    ...  ${MCTP_BASE_INTERFACE}  BindingID
    Should End With  ${binding_id}  MctpOverI3c
    ${medium}=  Get DBus Property  ${MCTP_I3C_SERVICE}  ${MCTP_OBJECT_PATH}
    ...  ${MCTP_BASE_INTERFACE}  BindingMediumID
    Should Contain  ${medium}  I3c
    ${eid}=  Get DBus Property  ${MCTP_I3C_SERVICE}  ${MCTP_OBJECT_PATH}
    ...  ${MCTP_BASE_INTERFACE}  Eid
    Should Be True  ${eid} != 0  msg=The BMC has no MCTP EID on I3C
    ${discovered}=  Get DBus Property  ${MCTP_I3C_SERVICE}  ${MCTP_OBJECT_PATH}
    ...  xyz.openbmc_project.MCTP.Binding.I3C  DiscoveredFlag
    Should End With  ${discovered}  .Discovered
    Log  BMC EID ${eid} on ${medium}


Verify MCTP Endpoints Are Discovered Over I3C
    [Documentation]  Verify the BMC found the expected number of MCTP
    ...              endpoints on the I3C bus.
    [Tags]  Verify_MCTP_Endpoints_Are_Discovered_Over_I3C

    ${count}=  Get Length  ${MCTP_I3C_EIDS}
    Log  ${count} MCTP endpoints over I3C: ${MCTP_I3C_EIDS}
    Should Be True  ${count} >= ${MCTP_I3C_MIN_ENDPOINTS}
    ...  msg=Found ${count} MCTP endpoints over I3C, expected at least ${MCTP_I3C_MIN_ENDPOINTS}


Verify MCTP Control Get Endpoint ID Over I3C
    [Documentation]  Send Get Endpoint ID to each endpoint and verify that
    ...              it returns its own EID.
    [Tags]  Verify_MCTP_Control_Get_Endpoint_ID_Over_I3C

    Skip If No Endpoints
    FOR  ${eid}  IN  @{MCTP_I3C_EIDS}
        ${response}=  MCTP Control Request  ${MCTP_I3C_SERVICE}  ${eid}  ${CMD_GET_ENDPOINT_ID}
        Should Be Equal As Integers  ${response}[4]  ${eid}
        ...  msg=EID ${eid} reported EID ${response}[4]
    END


Verify MCTP Control Get Version Support Over I3C
    [Documentation]  Send Get MCTP Version Support for the base
    ...              specification to each endpoint and verify that it
    ...              supports MCTP 1.x.
    [Tags]  Verify_MCTP_Control_Get_Version_Support_Over_I3C

    Skip If No Endpoints
    FOR  ${eid}  IN  @{MCTP_I3C_EIDS}
        # 0xFF selects the MCTP base specification version.
        ${response}=  MCTP Control Request  ${MCTP_I3C_SERVICE}  ${eid}
        ...  ${CMD_GET_VERSION_SUPPORT}  0xff
        ${versions}=  Decode MCTP Versions  ${response}
        Log  EID ${eid} supports MCTP ${versions}
        Should Not Be Empty  ${versions}
        ${majors}=  Evaluate  [v.split('.')[0] for v in $versions]
        Should Contain  ${majors}  1  msg=EID ${eid} does not support MCTP 1.x
    END


Verify MCTP Control Get Message Type Support Over I3C
    [Documentation]  Send Get Message Type Support to each endpoint and
    ...              verify that it matches the types the BMC published on
    ...              D-Bus.
    [Tags]  Verify_MCTP_Control_Get_Message_Type_Support_Over_I3C

    Skip If No Endpoints
    FOR  ${eid}  IN  @{MCTP_I3C_EIDS}
        ${response}=  MCTP Control Request  ${MCTP_I3C_SERVICE}  ${eid}
        ...  ${CMD_GET_MESSAGE_TYPE_SUPPORT}
        ${count}=  Set Variable  ${response}[4]
        ${reported}=  Evaluate  sorted(set($response[5:5 + ${count}]))
        ${published}=  Get Published MCTP Message Types  ${eid}
        Log  EID ${eid}: endpoint reports ${reported}, D-Bus publishes ${published}
        Lists Should Be Equal  ${reported}  ${published}
    END


Verify Intel Vendor Defined Messages Over I3C
    [Documentation]  Verify that endpoints supporting PCI vendor defined
    ...              messages are Intel endpoints (vendor ID 0x8086).
    [Tags]  Verify_Intel_Vendor_Defined_Messages_Over_I3C

    Skip If No Endpoints
    ${checked}=  Set Variable  ${0}
    FOR  ${eid}  IN  @{MCTP_I3C_EIDS}
        ${path}=  Set Variable  ${MCTP_OBJECT_PATH}/device/${eid}
        ${vdpci}=  Get DBus Property  ${MCTP_I3C_SERVICE}  ${path}
        ...  xyz.openbmc_project.MCTP.SupportedMessageTypes  VDPCI
        IF  '${vdpci}' != 'true'  CONTINUE
        ${vendor}=  Get DBus Property  ${MCTP_I3C_SERVICE}  ${path}
        ...  xyz.openbmc_project.MCTP.PCIVendorDefined  VendorID
        Should Be Equal As Strings  ${vendor.lower()}  0x8086
        ${checked}=  Evaluate  ${checked} + 1
    END
    Should Be True  ${checked} > 0  msg=No endpoint supports PCI vendor defined messages


Verify MCTP Over I3C Reliability
    [Documentation]  Send Get Endpoint ID to every endpoint repeatedly and
    ...              verify that every request succeeds.
    [Tags]  Verify_MCTP_Over_I3C_Reliability

    Skip If No Endpoints
    ${eids}=  Catenate  @{MCTP_I3C_EIDS}
    # Run the loop on the BMC so SSH latency is not part of the result.
    # BusyBox date has no %N, so time the loop with /proc/uptime.
    ${cmd}=  Catenate  start=$(cut -d' ' -f1 /proc/uptime);
    ...  ok=$(for i in $(seq ${MCTP_STRESS_LOOPS}); do for e in ${eids}; do
    ...  busctl call ${MCTP_I3C_SERVICE} ${MCTP_OBJECT_PATH} ${MCTP_BASE_INTERFACE}
    ...  SendReceiveMctpMessagePayload yayq $e 3 0 0x80 ${CMD_GET_ENDPOINT_ID} ${MCTP_TIMEOUT_MS};
    ...  done; done | grep -c '^ay [0-9]* 0 0 2 0 ');
    ...  end=$(cut -d' ' -f1 /proc/uptime);
    ...  echo $ok $(awk "BEGIN {print int(($end - $start) * 1000)}")
    ${stdout}  ${stderr}  ${rc}=  BMC Execute Command  ${cmd}  ignore_err=1
    @{result}=  Split String  ${stdout}
    ${count}=  Get Length  ${MCTP_I3C_EIDS}
    ${total}=  Evaluate  ${MCTP_STRESS_LOOPS} * ${count}
    Log  ${result}[0]/${total} Get Endpoint ID requests passed in ${result}[1] ms
    Should Be Equal As Integers  ${result}[0]  ${total}
    ...  msg=Only ${result}[0] of ${total} MCTP requests passed

*** Keywords ***

Suite Setup Execution
    [Documentation]  Read the MCTP endpoints found on the I3C bus.

    ${eids}=  Get MCTP Endpoint EIDs  ${MCTP_I3C_SERVICE}
    Set Suite Variable  @{MCTP_I3C_EIDS}  @{eids}


Skip If No Endpoints
    [Documentation]  Fail the test when no endpoint was discovered.

    Should Not Be Empty  ${MCTP_I3C_EIDS}  msg=No MCTP endpoint found over I3C


Decode MCTP Versions
    [Documentation]  Return the versions in a Get MCTP Version Support
    ...              response as "major.minor" strings.
    [Arguments]  ${response}

    # Description of argument(s):
    # response  The response bytes. Byte 4 is the entry count and each
    #           entry is 4 bytes: major, minor, update, alpha. The major
    #           and minor bytes are 0xF0 plus the BCD digit.

    ${versions}=  Evaluate
    ...  ['%d.%d' % ($response[i] & 0x0f, $response[i + 1] & 0x0f) for i in range(5, 5 + 4 * $response[4], 4)]
    RETURN  ${versions}


Get Published MCTP Message Types
    [Documentation]  Return the message type codes the BMC publishes on
    ...              D-Bus for an endpoint, without MCTP control.
    [Arguments]  ${eid}

    # Description of argument(s):
    # eid  The endpoint ID.

    @{types}=  Create List
    FOR  ${name}  ${code}  IN  &{MCTP_MESSAGE_TYPES}
        IF  '${name}' == 'MctpControl'  CONTINUE
        ${value}=  Get DBus Property  ${MCTP_I3C_SERVICE}  ${MCTP_OBJECT_PATH}/device/${eid}
        ...  xyz.openbmc_project.MCTP.SupportedMessageTypes  ${name}
        IF  '${value}' == 'true'  Append To List  ${types}  ${${code}}
    END
    ${types}=  Evaluate  sorted($types)
    RETURN  ${types}
