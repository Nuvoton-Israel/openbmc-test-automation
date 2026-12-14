*** Settings ***
Documentation    Verify the Intel service configuration manager, which lets
...              an administrator turn BMC services on and off. The tests
...              turn IPMI over LAN and KVM off and on again and always
...              restore them.

Resource         intel_utils.resource
Resource         ../../lib/bmc_redfish_resource.robot
Resource         ../../lib/openbmc_ffdc.robot

Suite Setup      Redfish.Login
Suite Teardown   Run Keyword And Ignore Error  Redfish.Logout
Test Teardown    FFDC On Test Case Fail

Test Tags        Intel_Service_Config

*** Variables ***

${SRVCFG_SERVICE}      xyz.openbmc_project.Control.Service.Manager
${SRVCFG_ROOT}         /xyz/openbmc_project/control/service
${SRVCFG_IF}           xyz.openbmc_project.Control.Service.Attributes
@{SRVCFG_EXPECTED}     bmcweb  dropbear  phosphor_2dipmi_2dnet_40eth0  start_2dipkvm
${IPMI_NET_OBJECT}     phosphor_2dipmi_2dnet_40eth0
${KVM_OBJECT}          start_2dipkvm

*** Test Cases ***

Verify Service Config Manager Lists BMC Services
    [Documentation]  Verify the service configuration manager controls the
    ...              web server, SSH, IPMI over LAN and KVM services.
    [Tags]  Verify_Service_Config_Manager_Lists_BMC_Services

    ${stdout}  ${stderr}  ${rc}=  BMC Execute Command
    ...  busctl tree --list ${SRVCFG_SERVICE} | sed -n 's#^${SRVCFG_ROOT}/##p'
    @{services}=  Split To Lines  ${stdout}
    Log  Configurable services: ${services}
    FOR  ${service}  IN  @{SRVCFG_EXPECTED}
        List Should Contain Value  ${services}  ${service}
    END


Verify IPMI Over LAN Can Be Disabled And Enabled Through Redfish
    [Documentation]  Turn IPMI over LAN off and on through the Redfish
    ...              NetworkProtocol resource and verify the service follows.
    [Tags]  Verify_IPMI_Over_LAN_Can_Be_Disabled_And_Enabled_Through_Redfish

    Set Redfish IPMI Protocol  ${False}
    Wait Until Keyword Succeeds  1 min  5 s  Service Running Should Be  ${IPMI_NET_OBJECT}  false
    Set Redfish IPMI Protocol  ${True}
    Wait Until Keyword Succeeds  1 min  5 s  Service Running Should Be  ${IPMI_NET_OBJECT}  true
    [Teardown]  Run Keywords  Set Redfish IPMI Protocol  ${True}
    ...  AND  FFDC On Test Case Fail


Verify KVM Can Be Disabled And Enabled
    [Documentation]  Turn the KVM service off and on through the service
    ...              configuration manager and verify Redfish follows.
    [Tags]  Verify_KVM_Can_Be_Disabled_And_Enabled

    Set Service Enabled  ${KVM_OBJECT}  false
    Wait Until Keyword Succeeds  1 min  5 s  Service Running Should Be  ${KVM_OBJECT}  false
    Set Service Enabled  ${KVM_OBJECT}  true
    Wait Until Keyword Succeeds  1 min  5 s  Service Running Should Be  ${KVM_OBJECT}  true
    ${console}=  Redfish.Get Attribute  /redfish/v1/Managers/bmc  GraphicalConsole
    Should Be True  ${console}[ServiceEnabled]
    [Teardown]  Run Keywords  Set Service Enabled  ${KVM_OBJECT}  true
    ...  AND  FFDC On Test Case Fail

*** Keywords ***

Set Redfish IPMI Protocol
    [Documentation]  Turn IPMI over LAN on or off through Redfish.
    [Arguments]  ${enabled}

    # Description of argument(s):
    # enabled  True or False.

    Redfish.Patch  /redfish/v1/Managers/bmc/NetworkProtocol
    ...  body={'IPMI': {'ProtocolEnabled': ${enabled}}}
    ...  valid_status_codes=[${HTTP_OK}, ${HTTP_NO_CONTENT}]


Set Service Enabled
    [Documentation]  Turn a service on or off through the service
    ...              configuration manager.
    [Arguments]  ${object}  ${enabled}

    # Description of argument(s):
    # object   The service object name under the service root.
    # enabled  true or false.

    BMC Execute Command
    ...  busctl set-property ${SRVCFG_SERVICE} ${SRVCFG_ROOT}/${object} ${SRVCFG_IF} Enabled b ${enabled}
    BMC Execute Command
    ...  busctl set-property ${SRVCFG_SERVICE} ${SRVCFG_ROOT}/${object} ${SRVCFG_IF} Running b ${enabled}


Service Running Should Be
    [Documentation]  Fail unless a service Running property is as expected.
    [Arguments]  ${object}  ${expected}

    # Description of argument(s):
    # object    The service object name under the service root.
    # expected  true or false.

    ${running}=  Get DBus Property  ${SRVCFG_SERVICE}  ${SRVCFG_ROOT}/${object}
    ...  ${SRVCFG_IF}  Running
    Should Be Equal  ${running}  ${expected}
