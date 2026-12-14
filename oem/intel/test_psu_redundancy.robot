*** Settings ***
Documentation    Verify the power supplies and the Intel PSU redundancy
...              manager: each PSU is present and healthy, and cold
...              redundancy is configured for the installed PSUs.

Resource         intel_utils.resource
Resource         ../../lib/bmc_redfish_resource.robot
Resource         ../../lib/openbmc_ffdc.robot

Suite Setup      Redfish.Login
Suite Teardown   Run Keyword And Ignore Error  Redfish.Logout
Test Teardown    FFDC On Test Case Fail

Test Tags        Intel_PSU_Redundancy

*** Variables ***

${CHASSIS_ID}           chassis
${PSU_COUNT}            2
${PSU_REDUNDANCY_PATH}  /xyz/openbmc_project/control/power_supply_redundancy
${PSU_REDUNDANCY_IF}    xyz.openbmc_project.Control.PowerSupplyRedundancy

*** Test Cases ***

Verify Power Supplies Are Present And Healthy
    [Documentation]  Verify Redfish lists the installed PSUs and each one is
    ...              enabled and healthy.
    [Tags]  Verify_Power_Supplies_Are_Present_And_Healthy

    ${uri}=  Set Variable  /redfish/v1/Chassis/${CHASSIS_ID}/PowerSubsystem/PowerSupplies
    ${members}=  Redfish.Get Attribute  ${uri}  Members
    ${count}=  Get Length  ${members}
    Should Be Equal As Integers  ${count}  ${PSU_COUNT}
    FOR  ${member}  IN  @{members}
        ${psu}=  Redfish.Get Properties  ${member}[@odata.id]
        Log  ${psu}[Id]: ${psu}[Status]
        Should Be Equal  ${psu}[Status][State]  Enabled  msg=${psu}[Id] is not enabled
        Should Be Equal  ${psu}[Status][Health]  OK  msg=${psu}[Id] is not healthy
    END


Verify PSU Redundancy Manager Sees All PSUs
    [Documentation]  Verify the PSU redundancy manager counts the installed
    ...              PSUs.
    [Tags]  Verify_PSU_Redundancy_Manager_Sees_All_PSUs

    ${number}=  Get PSU Redundancy Property  PSUNumber
    Should Be Equal As Integers  ${number}  ${PSU_COUNT}


Verify PSU Cold Redundancy Configuration
    [Documentation]  Verify cold redundancy finished its configuration and
    ...              the rotation settings are valid.
    [Tags]  Verify_PSU_Cold_Redundancy_Configuration

    ${status}=  Get PSU Redundancy Property  ColdRedundancyStatus
    ${count}=  Get PSU Redundancy Property  RedundantCount
    ${rotation}=  Get PSU Redundancy Property  RotationEnabled
    ${period}=  Get PSU Redundancy Property  PeriodOfRotation
    Log  Cold redundancy ${status}, redundant count ${count}, rotation ${rotation} every ${period} s
    Should End With  ${status}  .completed
    Should Be True  ${count} >= 1
    Should Be True  ${period} > 0

*** Keywords ***

Get PSU Redundancy Property
    [Documentation]  Return a property of the PSU redundancy manager.
    [Arguments]  ${property}

    # Description of argument(s):
    # property  The property name.

    ${value}=  Get DBus Property  xyz.openbmc_project.PSURedundancy
    ...  ${PSU_REDUNDANCY_PATH}  ${PSU_REDUNDANCY_IF}  ${property}
    RETURN  ${value}
