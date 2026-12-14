*** Settings ***
Documentation    Verify Intel Node Manager on the BMC through its Redfish OEM
...              interface: the power domains, the platform power readings,
...              the policy triggers and the power limit policy lifecycle.
...
...              The policy test uses a volatile policy with a limit far above
...              the platform power, so it never throttles the host, and it
...              deletes the policy at the end.

Resource         ../../lib/resource.robot
Resource         ../../lib/bmc_redfish_resource.robot
Resource         ../../lib/openbmc_ffdc.robot
Library          Collections

Suite Setup      Redfish.Login
Suite Teardown   Run Keyword And Ignore Error  Redfish.Logout
Test Teardown    FFDC On Test Case Fail

Test Tags        Intel_Node_Manager

*** Variables ***

${NM_URI}               /redfish/v1/Managers/bmc/Oem/Intel/NodeManager
@{NM_DOMAINS}           ACTotalPlatformPower  CPUSubsystem  MemorySubsystem
...                     HWProtection  PCIe
@{NM_TRIGGERS}          AlwaysOn  InletTemperature
${NM_POWER_DOMAIN}      ACTotalPlatformPower
${NM_TEST_POLICY}       AutoTestPolicy
# The test policy limit in watts. It must be above the platform power.
${NM_TEST_LIMIT}        1000

*** Test Cases ***

Verify Node Manager Is Enabled
    [Documentation]  Verify Node Manager is enabled and healthy and reports
    ...              its version.
    [Tags]  Verify_Node_Manager_Is_Enabled

    ${nm}=  Redfish.Get Properties  ${NM_URI}
    Log  Node Manager version ${nm}[NmVersion], max policies ${nm}[MaxNumberOfPolicies]
    Should Be Equal  ${nm}[Status][State]  Enabled
    Should Be Equal  ${nm}[Status][Health]  OK
    Should Not Be Empty  ${nm}[NmVersion]


Verify Node Manager Power Domains
    [Documentation]  Verify Node Manager provides the expected power domains
    ...              and that they are enabled.
    [Tags]  Verify_Node_Manager_Power_Domains

    ${members}=  Redfish.Get Attribute  ${NM_URI}/Domains  Members
    ${domains}=  Evaluate  [m['@odata.id'].split('/')[-1] for m in $members]
    Log  Node Manager domains: ${domains}
    FOR  ${domain}  IN  @{NM_DOMAINS}
        List Should Contain Value  ${domains}  ${domain}
        ${status}=  Redfish.Get Attribute  ${NM_URI}/Domains/${domain}  Status
        Should Be Equal  ${status}[State]  Enabled  msg=Domain ${domain} is not enabled
    END


Verify Node Manager Platform Power Reading
    [Documentation]  Verify Node Manager measures the platform power and the
    ...              current, minimum and maximum readings are consistent.
    [Tags]  Verify_Node_Manager_Platform_Power_Reading

    ${power}=  Get Domain Power Statistics  ${NM_POWER_DOMAIN}
    Log  ${NM_POWER_DOMAIN} power: ${power}
    Should Be True  ${power}[MeasurementState]  msg=Power is not being measured
    Should Be True  ${power}[Current] > 0
    Should Be True  ${power}[Min] <= ${power}[Current] <= ${power}[Max]
    ...  msg=Current power is outside the min/max range


Verify Node Manager Policy Triggers
    [Documentation]  Verify Node Manager provides the expected policy triggers.
    [Tags]  Verify_Node_Manager_Policy_Triggers

    ${members}=  Redfish.Get Attribute  ${NM_URI}/Triggers  Members
    ${triggers}=  Evaluate  [m['@odata.id'].split('/')[-1] for m in $members]
    Log  Node Manager triggers: ${triggers}
    FOR  ${trigger}  IN  @{NM_TRIGGERS}
        List Should Contain Value  ${triggers}  ${trigger}
    END


Verify Node Manager Power Limit Policy Lifecycle
    [Documentation]  Create a power limit policy, enable and disable it, and
    ...              delete it.
    [Tags]  Verify_Node_Manager_Power_Limit_Policy_Lifecycle

    Run Keyword And Ignore Error  Redfish.Delete  ${NM_URI}/Policies/${NM_TEST_POLICY}
    ${body}=  Create Dictionary  Id=${NM_TEST_POLICY}  Domain=${NM_POWER_DOMAIN}
    ...  Limit=${${NM_TEST_LIMIT}}  CorrectionInMs=${6000}
    ...  StatisticsReportingPeriod=PT10S  PolicyStorage=Volatile
    ...  PowerCorrectionType=Auto  LimitException=NoAction  ComponentId=${255}
    ${trigger}=  Create Dictionary  TriggerType=AlwaysOn  TriggerLimit=${0}
    ${status}=  Create Dictionary  State=Disabled
    Set To Dictionary  ${body}  Trigger=${trigger}  Status=${status}
    Redfish.Post  ${NM_URI}/Policies  body=${body}
    ...  valid_status_codes=[${HTTP_OK}, ${HTTP_CREATED}]

    ${policy}=  Redfish.Get Properties  ${NM_URI}/Policies/${NM_TEST_POLICY}
    Should Be Equal As Integers  ${policy}[Limit]  ${NM_TEST_LIMIT}
    Should Be Equal  ${policy}[PolicyStorage]  Volatile
    Should End With  ${policy}[Domain][@odata.id]  /${NM_POWER_DOMAIN}

    Change Policy State  Enabled
    Change Policy State  Disabled

    Redfish.Delete  ${NM_URI}/Policies/${NM_TEST_POLICY}
    ...  valid_status_codes=[${HTTP_OK}, ${HTTP_NO_CONTENT}]
    Redfish.Get  ${NM_URI}/Policies/${NM_TEST_POLICY}
    ...  valid_status_codes=[${HTTP_NOT_FOUND}]
    [Teardown]  Run Keywords
    ...  Run Keyword And Ignore Error  Redfish.Delete  ${NM_URI}/Policies/${NM_TEST_POLICY}
    ...  AND  FFDC On Test Case Fail


Verify Node Manager Throttling Status
    [Documentation]  Verify Node Manager reports its throttling status.
    [Tags]  Verify_Node_Manager_Throttling_Status

    ${status}=  Redfish.Get Properties  ${NM_URI}/ThrottlingStatus
    Log  Throttling events: ${status}[Events]
    Dictionary Should Contain Key  ${status}  Events

*** Keywords ***

Get Domain Power Statistics
    [Documentation]  Return the "Power" statistics of a Node Manager domain.
    [Arguments]  ${domain}

    # Description of argument(s):
    # domain  The Node Manager domain name.

    ${statistics}=  Redfish.Get Attribute  ${NM_URI}/Domains/${domain}  Statistics
    FOR  ${entry}  IN  @{statistics}
        IF  '${entry}[Name]' == 'Power'  RETURN  ${entry}
    END
    Fail  Domain ${domain} has no Power statistics


Change Policy State
    [Documentation]  Change the state of the test policy and verify it.
    [Arguments]  ${state}

    # Description of argument(s):
    # state  Enabled or Disabled.

    Redfish.Post  ${NM_URI}/Policies/${NM_TEST_POLICY}/Actions/Policy.ChangeState
    ...  body={'State': '${state}'}  valid_status_codes=[${HTTP_OK}, ${HTTP_NO_CONTENT}]
    ${status}=  Redfish.Get Attribute  ${NM_URI}/Policies/${NM_TEST_POLICY}  Status
    Should Be Equal  ${status}[State]  ${state}
