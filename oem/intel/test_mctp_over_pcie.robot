*** Settings ***
Documentation    Verify MCTP over PCIe VDM between the BMC and the host.
...              On Intel platforms the host (BIOS or OS) is the PCIe MCTP
...              bus owner and assigns the BMC an EID, so these tests show
...              that the host and the BMC completed MCTP discovery.
...
...              Requirements: the host is booted and its MCTP bus owner is
...              enabled.

Resource         intel_utils.resource
Resource         ../../lib/openbmc_ffdc.robot

Test Teardown    FFDC On Test Case Fail

Test Tags        Intel_MCTP_Over_PCIe

*** Variables ***

${MCTP_PCIE_SERVICE}    xyz.openbmc_project.MCTP_PCIe

*** Test Cases ***

Verify MCTP Over PCIe VDM Binding
    [Documentation]  Verify the BMC runs an MCTP over PCIe VDM binding.
    [Tags]  Verify_MCTP_Over_PCIe_VDM_Binding

    ${binding_id}=  Get DBus Property  ${MCTP_PCIE_SERVICE}  ${MCTP_OBJECT_PATH}
    ...  ${MCTP_BASE_INTERFACE}  BindingID
    Should End With  ${binding_id}  MctpOverPcieVdm


Verify Host Assigned An MCTP EID Over PCIe
    [Documentation]  Verify the host bus owner assigned the BMC an EID.
    [Tags]  Verify_Host_Assigned_An_MCTP_EID_Over_PCIe

    ${eid}=  Get DBus Property  ${MCTP_PCIE_SERVICE}  ${MCTP_OBJECT_PATH}
    ...  ${MCTP_BASE_INTERFACE}  Eid
    Log  BMC EID over PCIe: ${eid}
    Should Be True  ${eid} != 0
    ...  msg=The host has not assigned the BMC an MCTP EID over PCIe (EID 0)
