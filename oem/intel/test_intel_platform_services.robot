*** Settings ***
Documentation    Verify the Intel platform services on the BMC are running
...              and publish their objects: TPMI, PMT, telemetry, DIMM
...              access, domain mapping, beep codes, MMBI and eSPI host
...              interfaces, virtual GPIO, the security modes and the
...              At-Scale Debug default state.

Resource         intel_utils.resource
Resource         ../../lib/openbmc_ffdc.robot

Test Teardown    FFDC On Test Case Fail

Test Tags        Intel_Platform_Services

*** Variables ***

# D-Bus service and an object path it must publish.
&{INTEL_DBUS_OBJECTS}
...  com.intel.TPMI=/com/intel/tpmi/cpu0
...  com.intel.DIMM=/com/intel/DimmReference
...  com.intel.DomainMapper=/
...  xyz.openbmc_project.Pmt=/xyz/openbmc_project/Pmt
...  xyz.openbmc_project.Telemetry=/
...  xyz.openbmc_project.BeepCode=/xyz/openbmc_project/BeepCode
...  xyz.openbmc_project.Smbios.MDR_V2=/
...  xyz.openbmc_project.CupsService=/xyz/openbmc_project/CupsService

@{MMBI_DEVICES}          mmbi_0_ras_offload  mmbi_1_nosmm
@{ESPI_DEVICES}          espi-pltrstn  espi-smi
${VGPIO_UNIT}            xyz.openbmc_project.vgpio-manager.service
${ASD_UNIT}              com.intel.AtScaleDebug.service

*** Test Cases ***

Verify Intel Platform Services Publish Their Objects
    [Documentation]  Verify each Intel service is on D-Bus and publishes its
    ...              main object.
    [Tags]  Verify_Intel_Platform_Services_Publish_Their_Objects

    FOR  ${service}  ${path}  IN  &{INTEL_DBUS_OBJECTS}
        ${stdout}  ${stderr}  ${rc}=  BMC Execute Command
        ...  busctl tree --list ${service} | grep -qx '${path}' && echo found
        ...  ignore_err=1
        Should Be Equal  ${stdout.strip()}  found  msg=${service} does not publish ${path}
    END


Verify MMBI Host Interface Channels
    [Documentation]  Verify the MMBI (memory mapped BMC interface) channels
    ...              that the host uses for RAS offload are present.
    [Tags]  Verify_MMBI_Host_Interface_Channels

    Device Nodes Should Exist  @{MMBI_DEVICES}


Verify ESPI Host Interface Devices
    [Documentation]  Verify the eSPI platform reset and SMI devices are
    ...              present.
    [Tags]  Verify_ESPI_Host_Interface_Devices

    Device Nodes Should Exist  @{ESPI_DEVICES}


Verify Virtual GPIO Manager Started
    [Documentation]  Verify the eSPI virtual GPIO manager configured the
    ...              virtual wires without error.
    [Tags]  Verify_Virtual_GPIO_Manager_Started

    ${stdout}  ${stderr}  ${rc}=  BMC Execute Command
    ...  systemctl show -p ActiveState -p Result ${VGPIO_UNIT}
    Should Contain  ${stdout}  ActiveState=active
    Should Contain  ${stdout}  Result=success


Verify Special Mode Is Off
    [Documentation]  Verify the BMC is not in manufacturing or validation
    ...              special mode.
    [Tags]  Verify_Special_Mode_Is_Off

    ${mode}=  Get DBus Property  xyz.openbmc_project.SpecialMode
    ...  /xyz/openbmc_project/security/special_mode
    ...  xyz.openbmc_project.Security.SpecialMode  SpecialMode
    Should End With  ${mode}  .None


Verify Restriction Mode Is Reported
    [Documentation]  Verify the BMC reports its host interface restriction
    ...              mode.
    [Tags]  Verify_Restriction_Mode_Is_Reported

    ${mode}=  Get DBus Property  xyz.openbmc_project.RestrictionMode.Manager
    ...  /xyz/openbmc_project/control/security/restriction_mode
    ...  xyz.openbmc_project.Control.Security.RestrictionMode  RestrictionMode
    Log  Restriction mode: ${mode}
    Should Contain  ${mode}  RestrictionMode.Modes.


Verify At Scale Debug Is Installed And Off By Default
    [Documentation]  Verify the At-Scale Debug service is installed and is not
    ...              running, because it opens a host debug port.
    [Tags]  Verify_At_Scale_Debug_Is_Installed_And_Off_By_Default

    ${stdout}  ${stderr}  ${rc}=  BMC Execute Command
    ...  systemctl show -p LoadState -p ActiveState ${ASD_UNIT}
    Should Contain  ${stdout}  LoadState=loaded  msg=${ASD_UNIT} is not installed
    Should Contain  ${stdout}  ActiveState=inactive  msg=${ASD_UNIT} is running

*** Keywords ***

Device Nodes Should Exist
    [Documentation]  Fail unless every device node exists under /dev.
    [Arguments]  @{devices}

    # Description of argument(s):
    # devices  The device node names.

    FOR  ${device}  IN  @{devices}
        ${stdout}  ${stderr}  ${rc}=  BMC Execute Command
        ...  test -c /dev/${device} && echo found  ignore_err=1
        Should Be Equal  ${stdout.strip()}  found  msg=/dev/${device} is missing
    END
