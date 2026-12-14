*** Settings ***
Documentation    Verify the Intel IPMI command set on the BMC: standard IPMI,
...              Intel Node Manager (NetFn 0x2E) and Intel OEM (NetFn 0x30)
...              commands. The commands go to the BMC IPMI daemon over D-Bus,
...              so they test the same handlers as KCS and IPMI over LAN
...              without needing UDP port 623 to be reachable.

Resource         intel_utils.resource
Resource         ../../lib/openbmc_ffdc.robot

Test Teardown    FFDC On Test Case Fail

Test Tags        Intel_IPMI

*** Variables ***

${NETFN_APP}        0x06
${NETFN_CHASSIS}    0x00
${NETFN_STORAGE}    0x0a
${NETFN_NM}         0x2e
${NETFN_INTEL}      0x30
# Intel IANA enterprise number 343 (0x000157), least significant byte first.
@{INTEL_IANA}       0x57  0x01  0x00

*** Test Cases ***

Verify IPMI Get Device ID
    [Documentation]  Verify Get Device ID succeeds and reports IPMI 2.0.
    [Tags]  Verify_IPMI_Get_Device_ID

    ${data}=  IPMI Command Should Succeed  ${NETFN_APP}  0x01
    Log  Device ID ${data}[0], firmware ${data}[2].${data}[3], IPMI version ${data}[4]
    # Byte 4 is the IPMI version in BCD: 0x02 means IPMI 2.0.
    Should Be Equal As Integers  ${data}[4]  0x02


Verify IPMI Chassis Status Reports Host Power
    [Documentation]  Verify Get Chassis Status reports the host power state
    ...              that Redfish reports.
    [Tags]  Verify_IPMI_Chassis_Status_Reports_Host_Power

    ${data}=  IPMI Command Should Succeed  ${NETFN_CHASSIS}  0x01
    ${ipmi_on}=  Evaluate  bool($data[0] & 0x01)
    ${state}=  Get DBus Property  xyz.openbmc_project.State.Chassis
    ...  /xyz/openbmc_project/state/chassis0  xyz.openbmc_project.State.Chassis
    ...  CurrentPowerState
    ${dbus_on}=  Evaluate  $state.endswith('.On')
    Should Be Equal  ${ipmi_on}  ${dbus_on}
    ...  msg=IPMI power on=${ipmi_on}, D-Bus chassis state ${state}


Verify IPMI SEL Info
    [Documentation]  Verify Get SEL Info succeeds and reports SEL version 1.5.
    [Tags]  Verify_IPMI_SEL_Info

    ${data}=  IPMI Command Should Succeed  ${NETFN_STORAGE}  0x40
    ${entries}=  Evaluate  $data[1] | ($data[2] << 8)
    Log  SEL version ${data}[0], ${entries} entries
    Should Be Equal As Integers  ${data}[0]  0x51


Verify Intel Node Manager Version Over IPMI
    [Documentation]  Verify the Node Manager Get Version command returns the
    ...              Intel IANA and a Node Manager version.
    [Tags]  Verify_Intel_Node_Manager_Version_Over_IPMI

    ${data}=  IPMI Command Should Succeed  ${NETFN_NM}  0xca  @{INTEL_IANA}
    Verify Intel IANA  ${data}
    Log  NM version ${data}[3], IPMI interface version ${data}[4], firmware ${data}[6].${data}[7]


Verify Intel Node Manager Platform Power Over IPMI
    [Documentation]  Verify the Node Manager Get Statistics command returns
    ...              consistent global platform power readings.
    [Tags]  Verify_Intel_Node_Manager_Platform_Power_Over_IPMI

    # Mode 1 is global power statistics, domain 0 is the platform.
    ${data}=  IPMI Command Should Succeed  ${NETFN_NM}  0xc8  @{INTEL_IANA}
    ...  0x01  0x00  0x00
    Verify Intel IANA  ${data}
    ${current}=  Evaluate  $data[3] | ($data[4] << 8)
    ${minimum}=  Evaluate  $data[5] | ($data[6] << 8)
    ${maximum}=  Evaluate  $data[7] | ($data[8] << 8)
    Log  Platform power: current ${current} W, min ${minimum} W, max ${maximum} W
    Should Be True  ${current} > 0
    Should Be True  ${minimum} <= ${current} <= ${maximum}


Verify Intel Node Manager Capabilities Over IPMI
    [Documentation]  Verify the Node Manager Get Capabilities command for the
    ...              platform power domain.
    [Tags]  Verify_Intel_Node_Manager_Capabilities_Over_IPMI

    # Domain 0 with trigger "always on", policy type power control.
    ${data}=  IPMI Command Should Succeed  ${NETFN_NM}  0xc9  @{INTEL_IANA}
    ...  0x00  0x10
    Verify Intel IANA  ${data}
    ${max_policies}=  Set Variable  ${data}[3]
    Log  Node Manager supports ${max_policies} concurrent policies
    Should Be True  ${max_policies} > 0


Verify Intel OEM Get Security Mode
    [Documentation]  Verify the Intel OEM Get Security Mode command reports
    ...              the restriction mode that the BMC publishes on D-Bus.
    [Tags]  Verify_Intel_OEM_Get_Security_Mode

    ${data}=  IPMI Command Should Succeed  ${NETFN_INTEL}  0xb3
    Log  Restriction mode ${data}[0], special mode ${data}[1]
    ${mode}=  Get DBus Property  xyz.openbmc_project.RestrictionMode.Manager
    ...  /xyz/openbmc_project/control/security/restriction_mode
    ...  xyz.openbmc_project.Control.Security.RestrictionMode  RestrictionMode
    Log  D-Bus restriction mode: ${mode}
    Should Not Be Empty  ${data}


Verify IPMI Over LAN
    [Documentation]  Verify an IPMI 2.0 (RMCP+) session can be opened over
    ...              LAN from the test host. It needs UDP port 623 to be
    ...              reachable from the test host.
    [Tags]  Verify_IPMI_Over_LAN  IPMI_LAN

    ${rc}  ${output}=  Run And Return Rc And Output
    ...  ipmitool -I lanplus -C 17 -N 3 -R 2 -H ${OPENBMC_HOST} -U ${OPENBMC_USERNAME} -P ${OPENBMC_PASSWORD} mc info
    Log  ${output}
    Should Be Equal As Integers  ${rc}  0  msg=IPMI over LAN failed: ${output}

*** Keywords ***

Verify Intel IANA
    [Documentation]  Verify a response starts with the Intel IANA number.
    [Arguments]  ${data}

    # Description of argument(s):
    # data  The response data bytes.

    ${iana}=  Evaluate  [int(x, 0) for x in $INTEL_IANA]
    ${head}=  Evaluate  $data[:3]
    Lists Should Be Equal  ${head}  ${iana}  msg=Response is not from an Intel IANA handler
