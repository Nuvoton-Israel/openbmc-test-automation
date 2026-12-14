*** Settings ***
Documentation    Verify the BMC I3C subsystem on Intel platforms: the I3C
...              buses, the I3C hubs, the DDR5 SPD hub devices and the CPU
...              I3C target that carries MCTP and PECI.

Resource         intel_utils.resource
Resource         ../../lib/openbmc_ffdc.robot

Test Teardown    FFDC On Test Case Fail

Test Tags        Intel_I3C

*** Variables ***

${I3C_MIN_BUSES}           1
${I3C_MIN_HUBS}            1
# DDR5 SPD hubs (SPD5118) have a provisional ID that contains "5118".
${I3C_SPD_PID_PATTERN}     5118
${I3C_SPD_MIN_DEVICES}     1

*** Test Cases ***

Verify I3C Buses Are Registered
    [Documentation]  Verify the BMC registered its I3C buses.
    [Tags]  Verify_I3C_Buses_Are_Registered

    ${stdout}  ${stderr}  ${rc}=  BMC Execute Command
    ...  ls -d /sys/bus/i3c/devices/i3c-* | xargs -n1 basename
    @{buses}=  Split To Lines  ${stdout}
    ${count}=  Get Length  ${buses}
    Log  ${count} I3C buses: ${buses}
    Should Be True  ${count} >= ${I3C_MIN_BUSES}


Verify I3C Hubs Are Bound To The Hub Driver
    [Documentation]  Verify the I3C hubs were found and bound to i3c-hub.
    [Tags]  Verify_I3C_Hubs_Are_Bound_To_The_Hub_Driver

    @{hubs}=  Get I3C Devices Bound To  i3c-hub
    ${count}=  Get Length  ${hubs}
    Log  ${count} I3C hubs: ${hubs}
    Should Be True  ${count} >= ${I3C_MIN_HUBS}


Verify DDR5 SPD Hub Devices Are Enumerated On I3C
    [Documentation]  Verify the DDR5 SPD hub devices of the DIMMs were
    ...              enumerated on the I3C bus.
    [Tags]  Verify_DDR5_SPD_Hub_Devices_Are_Enumerated_On_I3C

    ${stdout}  ${stderr}  ${rc}=  BMC Execute Command
    ...  for d in /sys/bus/i3c/devices/*-*; do echo "\${d##*/} $(cat $d/pid)"; done | grep -i '${I3C_SPD_PID_PATTERN}' || true
    @{devices}=  Split To Lines  ${stdout}
    ${count}=  Get Length  ${devices}
    Log  ${count} SPD hub devices: ${devices}
    Should Be True  ${count} >= ${I3C_SPD_MIN_DEVICES}


Verify CPU I3C Target Carries MCTP And PECI
    [Documentation]  Verify each I3C target bound to the I3C MCTP driver also
    ...              provides a PECI over I3C controller.
    [Tags]  Verify_CPU_I3C_Target_Carries_MCTP_And_PECI

    @{targets}=  Get I3C Devices Bound To  i3c-mctp
    Should Not Be Empty  ${targets}  msg=No I3C device is bound to i3c-mctp
    FOR  ${target}  IN  @{targets}
        ${stdout}  ${stderr}  ${rc}=  BMC Execute Command
        ...  ls -d /sys/bus/i3c/devices/${target}/peci-i3c.* 2>/dev/null || true
        Log  MCTP target ${target}, PECI controller: ${stdout}
        Should Not Be Empty  ${stdout}  msg=${target} has no PECI over I3C controller
    END

*** Keywords ***

Get I3C Devices Bound To
    [Documentation]  Return the I3C devices bound to a driver.
    [Arguments]  ${driver}

    # Description of argument(s):
    # driver  The driver name, e.g. i3c-hub.

    ${stdout}  ${stderr}  ${rc}=  BMC Execute Command
    ...  ls /sys/bus/i3c/drivers/${driver} 2>/dev/null | grep -E '^[0-9]+-' || true
    @{devices}=  Split To Lines  ${stdout}
    RETURN  ${devices}
