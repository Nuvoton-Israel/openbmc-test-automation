*** Settings ***
Documentation    Verify Intel host management features that the BMC provides
...              over Redfish: CPU and DIMM telemetry read over PECI, Intel
...              CUPS utilization, on-demand CPU crashdump, BIOS POST codes,
...              the SMBIOS (MDRv2) CPU and memory inventory, the PCIe
...              inventory read over PECI and the BIOS attributes.
...
...              Requirements: the host is booted.

Resource         ../../lib/resource.robot
Resource         ../../lib/bmc_redfish_resource.robot
Resource         ../../lib/openbmc_ffdc.robot
Library          Collections
Library          intel_lib.py

Suite Setup      Redfish.Login
Suite Teardown   Run Keyword And Ignore Error  Redfish.Logout
Test Teardown    FFDC On Test Case Fail

Test Tags        Intel_Host_Features

*** Variables ***

${CHASSIS_ID}           chassis
${SYSTEM_ID}            system

# Sensor names under /redfish/v1/Chassis/<id>/Sensors.
@{CPU_TEMP_SENSORS}     temperature_Die_CPU1  temperature_DTS_CPU1
@{DIMM_TEMP_SENSORS}    temperature_DIMM_A1_CPU1
@{CPU_POWER_SENSORS}    power_Cpu_Power_Average_CPU1  power_Dimm_Power_Average_CPU1
...                     power_Platform_Power_Average_CPU1
${CPU_ENERGY_SENSOR}    energy_Cpu_Energy_CPU1
@{CUPS_SENSORS}         utilization_CupsIndex  utilization_HostCpuUtilization
...                     utilization_HostMemoryBandwidthUtilization
...                     utilization_HostPciBandwidthUtilization

${CPU_TEMP_MAX}         110
${DIMM_TEMP_MAX}        95
${CRASHDUMP_TIMEOUT}    10 min

*** Test Cases ***

Verify CPU Temperatures Read Over PECI
    [Documentation]  Verify the CPU die and DTS temperature sensors, which
    ...              the BMC reads over PECI, report valid readings.
    [Tags]  Verify_CPU_Temperatures_Read_Over_PECI

    FOR  ${sensor}  IN  @{CPU_TEMP_SENSORS}
        Verify Sensor Reading  ${sensor}  0  ${CPU_TEMP_MAX}
    END


Verify DIMM Temperatures Read Over PECI
    [Documentation]  Verify the DIMM temperature sensors, which the BMC reads
    ...              from the CPU over PECI, report valid readings.
    [Tags]  Verify_DIMM_Temperatures_Read_Over_PECI

    FOR  ${sensor}  IN  @{DIMM_TEMP_SENSORS}
        Verify Sensor Reading  ${sensor}  0  ${DIMM_TEMP_MAX}
    END


Verify CPU And DIMM Power Read Over PECI
    [Documentation]  Verify the CPU, DIMM and platform power sensors report
    ...              readings above zero.
    [Tags]  Verify_CPU_And_DIMM_Power_Read_Over_PECI

    FOR  ${sensor}  IN  @{CPU_POWER_SENSORS}
        Verify Sensor Reading  ${sensor}  0  10000
    END


Verify CPU Energy Counter Increases
    [Documentation]  Verify the CPU energy counter increases while the host
    ...              runs.
    [Tags]  Verify_CPU_Energy_Counter_Increases

    ${first}=  Get Sensor Reading  ${CPU_ENERGY_SENSOR}
    Sleep  10s
    ${second}=  Get Sensor Reading  ${CPU_ENERGY_SENSOR}
    Log  ${CPU_ENERGY_SENSOR}: ${first} J then ${second} J
    # The counter can wrap, so a decrease after a wrap is not a failure;
    # only an unchanged value is.
    Should Not Be Equal As Numbers  ${first}  ${second}
    ...  msg=${CPU_ENERGY_SENSOR} did not change in 10 seconds


Verify Intel CUPS Utilization Sensors
    [Documentation]  Verify the Intel CUPS (CPU utilization per second)
    ...              sensors report readings between 0 and 100 percent.
    [Tags]  Verify_Intel_CUPS_Utilization_Sensors

    FOR  ${sensor}  IN  @{CUPS_SENSORS}
        Verify Sensor Reading  ${sensor}  0  100  minimum_inclusive=${True}
    END


Verify On Demand CPU Crashdump
    [Documentation]  Collect an on-demand CPU crashdump over PECI and verify
    ...              the BMC stores a crashdump log that can be downloaded.
    ...              The host keeps running.
    [Tags]  Verify_On_Demand_CPU_Crashdump

    ${uri}=  Set Variable  /redfish/v1/Systems/${SYSTEM_ID}/LogServices/Crashdump
    ${before}=  Get Member Count  ${uri}/Entries
    Redfish.Post  ${uri}/Actions/LogService.CollectDiagnosticData
    ...  body={'DiagnosticDataType': 'OEM', 'OEMDiagnosticDataType': 'OnDemand'}
    ...  valid_status_codes=[${HTTP_OK}, ${HTTP_ACCEPTED}, ${HTTP_NO_CONTENT}]
    Wait Until Keyword Succeeds  ${CRASHDUMP_TIMEOUT}  15s
    ...  Member Count Should Be Greater  ${uri}/Entries  ${before}

    ${entries}=  Redfish.Get Attribute  ${uri}/Entries  Members
    ${entry}=  Redfish.Get Properties  ${entries}[-1][@odata.id]
    Log  Crashdump entry: ${entry}
    # The crashdump file is compressed; the helper decompresses and parses it.
    ${crashdump}=  Download Crashdump  https://${OPENBMC_HOST}${entry}[AdditionalDataURI]
    ...  ${OPENBMC_USERNAME}  ${OPENBMC_PASSWORD}
    ${text}=  Evaluate  json.dumps($crashdump)  modules=json
    Should Contain  ${text}  crash_data  msg=The crashdump has no crash_data section
    [Teardown]  Clear Crashdumps If Log Was Empty  ${uri}  ${before}


Verify BIOS POST Codes Are Logged
    [Documentation]  Verify the BMC logged BIOS POST codes for the current
    ...              host boot.
    [Tags]  Verify_BIOS_POST_Codes_Are_Logged

    ${uri}=  Set Variable  /redfish/v1/Systems/${SYSTEM_ID}/LogServices/PostCodes/Entries
    # Entries of the most recent boot have IDs starting with "B1-".
    ${members}=  Redfish.Get Attribute  ${uri}  Members
    Should Not Be Empty  ${members}  msg=No POST code is logged
    ${first_id}=  Set Variable  ${members}[0][Id]
    Should Start With  ${first_id}  B1-  msg=No POST code for the current boot
    Log  First POST code of the current boot: ${members}[0][MessageArgs]


Verify Processor Inventory From SMBIOS
    [Documentation]  Verify the host CPUs, which BIOS reports to the BMC in
    ...              SMBIOS tables (MDRv2), are listed in Redfish.
    [Tags]  Verify_Processor_Inventory_From_SMBIOS

    ${count}=  Get Member Count  /redfish/v1/Systems/${SYSTEM_ID}/Processors
    Should Be True  ${count} > 0  msg=Redfish lists no processor


Verify Memory Inventory From SMBIOS
    [Documentation]  Verify the host DIMMs, which BIOS reports to the BMC in
    ...              SMBIOS tables (MDRv2), are listed in Redfish.
    [Tags]  Verify_Memory_Inventory_From_SMBIOS

    ${count}=  Get Member Count  /redfish/v1/Systems/${SYSTEM_ID}/Memory
    Should Be True  ${count} > 0  msg=Redfish lists no DIMM


Verify PCIe Device Inventory Read Over PECI
    [Documentation]  Verify the host PCIe devices, which the BMC discovers by
    ...              reading PCI configuration space over PECI, are listed in
    ...              Redfish.
    [Tags]  Verify_PCIe_Device_Inventory_Read_Over_PECI

    ${count}=  Get Member Count  /redfish/v1/Systems/${SYSTEM_ID}/PCIeDevices
    Should Be True  ${count} > 0  msg=Redfish lists no PCIe device


Verify BIOS Attributes Are Published
    [Documentation]  Verify BIOS sent its setup attributes to the BMC, so
    ...              they can be read and changed through Redfish.
    [Tags]  Verify_BIOS_Attributes_Are_Published

    ${attributes}=  Redfish.Get Attribute  /redfish/v1/Systems/${SYSTEM_ID}/Bios  Attributes
    ${count}=  Get Length  ${attributes}
    Log  ${count} BIOS attributes
    Should Be True  ${count} > 0  msg=BIOS has not published any attribute

*** Keywords ***

Get Sensor Reading
    [Documentation]  Return the reading of a chassis sensor.
    [Arguments]  ${sensor}

    # Description of argument(s):
    # sensor  The sensor name under the chassis Sensors collection.

    ${properties}=  Redfish.Get Properties  /redfish/v1/Chassis/${CHASSIS_ID}/Sensors/${sensor}
    Should Not Be Equal  ${properties}[Reading]  ${None}  msg=${sensor} has no reading
    RETURN  ${properties}[Reading]


Verify Sensor Reading
    [Documentation]  Verify a sensor is healthy and its reading is in range.
    [Arguments]  ${sensor}  ${minimum}  ${maximum}  ${minimum_inclusive}=${False}

    # Description of argument(s):
    # sensor             The sensor name under the chassis Sensors collection.
    # minimum            The reading must be above this value.
    # maximum            The reading must be below this value.
    # minimum_inclusive  Allow the reading to equal the minimum.

    ${properties}=  Redfish.Get Properties  /redfish/v1/Chassis/${CHASSIS_ID}/Sensors/${sensor}
    ${reading}=  Set Variable  ${properties}[Reading]
    Log  ${sensor}: ${reading} ${properties}[ReadingUnits] ${properties}[Status]
    Should Not Be Equal  ${reading}  ${None}  msg=${sensor} has no reading
    Should Be Equal  ${properties}[Status][Health]  OK  msg=${sensor} health is not OK
    IF  ${minimum_inclusive}
        Should Be True  ${minimum} <= ${reading} < ${maximum}
        ...  msg=${sensor} reading ${reading} out of range
    ELSE
        Should Be True  ${minimum} < ${reading} < ${maximum}
        ...  msg=${sensor} reading ${reading} out of range
    END


Get Member Count
    [Documentation]  Return the number of members of a Redfish collection.
    [Arguments]  ${uri}

    # Description of argument(s):
    # uri  The collection URI.

    ${count}=  Redfish.Get Attribute  ${uri}  Members@odata.count
    RETURN  ${count}


Member Count Should Be Greater
    [Documentation]  Fail unless a collection has more members than before.
    [Arguments]  ${uri}  ${before}

    # Description of argument(s):
    # uri     The collection URI.
    # before  The earlier member count.

    ${count}=  Get Member Count  ${uri}
    Should Be True  ${count} > ${before}


Clear Crashdumps If Log Was Empty
    [Documentation]  Clear the crashdump log if it was empty before the test,
    ...              so the test does not delete crashdumps it did not make.
    [Arguments]  ${uri}  ${before}

    # Description of argument(s):
    # uri     The crashdump LogService URI.
    # before  The entry count before the test.

    IF  ${before} == 0
        Run Keyword And Ignore Error  Redfish.Post  ${uri}/Actions/LogService.ClearLog
        ...  body={}  valid_status_codes=[${HTTP_OK}, ${HTTP_NO_CONTENT}]
    END
    FFDC On Test Case Fail
