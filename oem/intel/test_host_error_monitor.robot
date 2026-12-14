*** Settings ***
Documentation    Verify the Intel host error monitoring: the BMC watches the
...              CPU error and thermal trip signals, none is asserted on a
...              healthy host, and the RAS and crashdump services that act
...              on these errors are running.

Resource         intel_utils.resource
Resource         ../../lib/openbmc_ffdc.robot

Test Teardown    FFDC On Test Case Fail

Test Tags        Intel_Host_Error_Monitor

*** Variables ***

${HEM_SERVICE}           xyz.openbmc_project.HostErrorMonitor
${HEM_MIN_SIGNALS}       1
@{RAS_UNITS}             com.intel.RAS.service  com.intel.crashdump.service
...                      xyz.openbmc_project.HostErrorMonitor.service

*** Test Cases ***

Verify Host Error Monitor Watches CPU Error Signals
    [Documentation]  Verify the host error monitor publishes the CPU error
    ...              and thermal trip signals it watches.
    [Tags]  Verify_Host_Error_Monitor_Watches_CPU_Error_Signals

    ${signals}=  Get Monitored Signals
    ${count}=  Get Length  ${signals}
    Log  ${count} monitored signals: ${signals}
    Should Be True  ${count} >= ${HEM_MIN_SIGNALS}


Verify No CPU Error Signal Is Asserted
    [Documentation]  Verify no CPU error or thermal trip signal is asserted.
    [Tags]  Verify_No_CPU_Error_Signal_Is_Asserted

    ${signals}=  Get Monitored Signals
    ${asserted}=  Evaluate  [s for s, v in $signals.items() if v == 'true']
    Should Be Empty  ${asserted}  msg=Asserted CPU error signals: ${asserted}


Verify RAS And Crashdump Services Are Running
    [Documentation]  Verify the services that log CPU errors and collect a
    ...              crashdump when the host fails are running.
    [Tags]  Verify_RAS_And_Crashdump_Services_Are_Running

    FOR  ${unit}  IN  @{RAS_UNITS}
        ${stdout}  ${stderr}  ${rc}=  BMC Execute Command  systemctl is-active ${unit}
        ...  ignore_err=1
        Should Be Equal  ${stdout.strip()}  active  msg=${unit} is not active
    END

*** Keywords ***

Get Monitored Signals
    [Documentation]  Return a dictionary of each monitored signal object and
    ...              the value of its Asserted property.

    # Find the interface with an Asserted property on each object.
    ${cmd}=  Catenate  for p in $(busctl tree --list ${HEM_SERVICE}); do
    ...  i=$(busctl introspect ${HEM_SERVICE} $p | awk '/ interface /{i=$1} /^\\.Asserted /{print i}');
    ...  [ -n "$i" ] && echo "$p $(busctl get-property ${HEM_SERVICE} $p $i Asserted)";
    ...  done; true
    ${stdout}  ${stderr}  ${rc}=  BMC Execute Command  ${cmd}
    &{signals}=  Create Dictionary
    FOR  ${line}  IN  @{stdout.splitlines()}
        @{fields}=  Split String  ${line}
        Set To Dictionary  ${signals}  ${fields}[0]  ${fields}[-1]
    END
    RETURN  ${signals}
