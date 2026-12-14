*** Settings ***
Documentation    Verify the BMC KVM (remote graphical console): the Redfish
...              GraphicalConsole settings, the KVM service and a VNC (RFB)
...              session that reads the host screen size from the BMC video
...              capture.

Resource         intel_utils.resource
Resource         ../../lib/bmc_redfish_resource.robot
Resource         ../../lib/openbmc_ffdc.robot

Suite Setup      Redfish.Login
Suite Teardown   Run Keyword And Ignore Error  Redfish.Logout
Test Teardown    FFDC On Test Case Fail

Test Tags        Intel_KVM

*** Variables ***

${KVM_PORT}            5900
${KVM_SRVCFG_PATH}     /xyz/openbmc_project/control/service/start_2dipkvm
# Smallest host screen the BMC video capture must report (VGA).
${KVM_MIN_WIDTH}       640
${KVM_MIN_HEIGHT}      480

*** Test Cases ***

Verify Redfish Graphical Console Is Enabled
    [Documentation]  Verify Redfish reports the KVM-IP graphical console as
    ...              enabled.
    [Tags]  Verify_Redfish_Graphical_Console_Is_Enabled

    ${console}=  Redfish.Get Attribute  /redfish/v1/Managers/bmc  GraphicalConsole
    Log  Graphical console: ${console}
    Should Be True  ${console}[ServiceEnabled]
    List Should Contain Value  ${console}[ConnectTypesSupported]  KVMIP


Verify KVM Service Is Running
    [Documentation]  Verify the KVM service is enabled and running.
    [Tags]  Verify_KVM_Service_Is_Running

    FOR  ${property}  IN  Enabled  Running
        ${value}=  Get DBus Property  xyz.openbmc_project.Control.Service.Manager
        ...  ${KVM_SRVCFG_PATH}  xyz.openbmc_project.Control.Service.Attributes  ${property}
        Should Be Equal  ${value}  true  msg=KVM service ${property} is ${value}
    END


Verify KVM Session Reports The Host Screen
    [Documentation]  Open a VNC session to the KVM server and verify it
    ...              reports a host screen size.
    [Tags]  Verify_KVM_Session_Reports_The_Host_Screen

    ${session}=  RFB Handshake  ${OPENBMC_HOST}  ${KVM_PORT}
    Log  KVM session: ${session}
    Should Start With  ${session}[version]  RFB 003.
    Dictionary Should Contain Key  ${session}  width
    ...  msg=The KVM server requires authentication this test does not support
    Should Be True
    ...  ${session}[width] >= ${KVM_MIN_WIDTH} and ${session}[height] >= ${KVM_MIN_HEIGHT}
    ...  msg=The BMC captured no valid host screen: ${session}[width]x${session}[height]
