*** Settings ***
Documentation    Verify PECI to the host CPUs over both transports the BMC
...              supports on Intel platforms: the legacy PECI wire and
...              PECI over I3C. Both transports must reach the same CPU and
...              return the same data.
...
...              Requirements: the host is powered on. peci_cmds is
...              installed on the BMC.

Resource         intel_utils.resource
Resource         ../../lib/openbmc_ffdc.robot

Test Teardown    FFDC On Test Case Fail

Test Tags        Intel_PECI

*** Variables ***

${PECI_WIRE_DEVICE}      /dev/peci-0
@{PECI_CPU_ADDRESSES}    0x30
# The PECI over I3C device of each CPU, in the order of PECI_CPU_ADDRESSES.
# PECI over I3C is point to point, so each CPU has its own device.
@{PECI_I3C_DEVICES}      /dev/peci-1

# Set to the expected CPUID (e.g. 0xa06d1) to also check the CPU model.
${EXPECTED_CPU_ID}       ${EMPTY}

# GetTemp returns the margin to TjMax, so a running CPU reads below 0.
${PECI_TEMP_MIN}         -128
${PECI_TEMP_MAX}         0
# Largest allowed difference between the two transports, in degrees C.
${PECI_TEMP_MAX_DELTA}   5

${PECI_STRESS_LOOPS}     200

*** Test Cases ***

Verify PECI Wire Ping
    [Documentation]  Ping each CPU over the PECI wire.
    [Tags]  Verify_PECI_Wire_Ping

    FOR  ${address}  IN  @{PECI_CPU_ADDRESSES}
        ${output}=  PECI Command  ${PECI_WIRE_DEVICE}  -a ${address} Ping
        Should Contain  ${output}  Succeeded  msg=PECI wire ping to ${address}: ${output}
    END


Verify PECI Over I3C Ping
    [Documentation]  Ping each CPU over PECI over I3C.
    [Tags]  Verify_PECI_Over_I3C_Ping

    FOR  ${address}  ${i3c_device}  IN ZIP  ${PECI_CPU_ADDRESSES}  ${PECI_I3C_DEVICES}
        ${output}=  PECI Command  ${i3c_device}  -a ${address} Ping
        Should Contain  ${output}  Succeeded  msg=PECI over I3C ping to ${address}: ${output}
    END


Verify PECI Over I3C Is Routed Through An I3C Controller
    [Documentation]  Verify that the PECI over I3C interface is a PECI
    ...              controller on an I3C target device of an I3C bus.
    [Tags]  Verify_PECI_Over_I3C_Is_Routed_Through_An_I3C_Controller

    FOR  ${i3c_device}  IN  @{PECI_I3C_DEVICES}
        ${name}=  Evaluate  os.path.basename($i3c_device)  modules=os
        ${stdout}  ${stderr}  ${rc}=  BMC Execute Command
        ...  readlink -f /sys/bus/peci/devices/${name}
        Log  ${i3c_device} sysfs path: ${stdout}
        Should Match Regexp  ${stdout}  \\.i3c/i3c-[0-9]+/[0-9]+-[0-9a-f]+/peci-i3c
        ...  msg=${i3c_device} is not attached to an I3C device: ${stdout}
    END


Verify CPU ID Is The Same Over PECI Wire And PECI Over I3C
    [Documentation]  Read the CPUID with RdPkgConfig over both transports
    ...              and verify that they match.
    [Tags]  Verify_CPU_ID_Is_The_Same_Over_PECI_Wire_And_PECI_Over_I3C

    FOR  ${address}  ${i3c_device}  IN ZIP  ${PECI_CPU_ADDRESSES}  ${PECI_I3C_DEVICES}
        ${wire_id}=  Read CPU ID Over PECI  ${PECI_WIRE_DEVICE}  ${address}
        ${i3c_id}=  Read CPU ID Over PECI  ${i3c_device}  ${address}
        Log  CPU ${address}: CPUID ${wire_id} over PECI wire, ${i3c_id} over I3C
        Should Be Equal  ${wire_id}  ${i3c_id}
        IF  '${EXPECTED_CPU_ID}' != '${EMPTY}'
            Should Be Equal  ${i3c_id}  ${EXPECTED_CPU_ID.lower()}
        END
    END


Verify CPU Temperature Over PECI Wire And PECI Over I3C
    [Documentation]  Read the CPU temperature with GetTemp over both
    ...              transports and verify the readings are valid and close.
    [Tags]  Verify_CPU_Temperature_Over_PECI_Wire_And_PECI_Over_I3C

    FOR  ${address}  ${i3c_device}  IN ZIP  ${PECI_CPU_ADDRESSES}  ${PECI_I3C_DEVICES}
        ${wire_temp}=  Read CPU Temperature Over PECI  ${PECI_WIRE_DEVICE}  ${address}
        ${i3c_temp}=  Read CPU Temperature Over PECI  ${i3c_device}  ${address}
        Log  CPU ${address}: margin to TjMax ${wire_temp} C (wire), ${i3c_temp} C (I3C)
        FOR  ${temp}  IN  ${wire_temp}  ${i3c_temp}
            Should Be True  ${PECI_TEMP_MIN} < ${temp} < ${PECI_TEMP_MAX}
            ...  msg=CPU ${address}: GetTemp ${temp} C out of range
        END
        Should Be True  abs(${wire_temp} - ${i3c_temp}) <= ${PECI_TEMP_MAX_DELTA}
        ...  msg=CPU ${address}: wire ${wire_temp} C and I3C ${i3c_temp} C differ
    END


Verify PECI Over I3C Reliability
    [Documentation]  Read the CPUID repeatedly over PECI over I3C and verify
    ...              that every request completes successfully.
    [Tags]  Verify_PECI_Over_I3C_Reliability

    FOR  ${address}  ${i3c_device}  IN ZIP  ${PECI_CPU_ADDRESSES}  ${PECI_I3C_DEVICES}
        Run PECI Stress  ${i3c_device}  ${address}
    END


Verify PECI Wire Reliability
    [Documentation]  Read the CPUID repeatedly over the PECI wire and verify
    ...              that every request completes successfully.
    [Tags]  Verify_PECI_Wire_Reliability

    FOR  ${address}  IN  @{PECI_CPU_ADDRESSES}
        Run PECI Stress  ${PECI_WIRE_DEVICE}  ${address}
    END

*** Keywords ***

Run PECI Stress
    [Documentation]  Send RdPkgConfig requests in a loop on the BMC and fail
    ...              if any request does not complete with success.
    [Arguments]  ${device}  ${address}

    # Description of argument(s):
    # device   The PECI device node.
    # address  The PECI client address of the CPU.

    # Run the loop on the BMC so SSH latency is not part of the result.
    # BusyBox date has no %N, so time the loop with /proc/uptime.
    ${cmd}=  Catenate  start=$(cut -d' ' -f1 /proc/uptime);
    ...  ok=$(for i in $(seq ${PECI_STRESS_LOOPS}); do
    ...  peci_cmds -d ${device} -a ${address} RdPkgConfig 0 0; done | grep -c cc:0x40);
    ...  end=$(cut -d' ' -f1 /proc/uptime);
    ...  echo $ok $(awk "BEGIN {print int(($end - $start) * 1000)}")
    ${stdout}  ${stderr}  ${rc}=  BMC Execute Command  ${cmd}  ignore_err=1
    @{result}=  Split String  ${stdout}
    Log  ${device} ${address}: ${result}[0]/${PECI_STRESS_LOOPS} passed in ${result}[1] ms
    Should Be Equal As Integers  ${result}[0]  ${PECI_STRESS_LOOPS}
    ...  msg=${device} ${address}: only ${result}[0] of ${PECI_STRESS_LOOPS} requests passed
