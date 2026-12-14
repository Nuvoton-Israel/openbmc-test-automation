#!/usr/bin/env python3

r"""
Variables for the Intel BHS Beechnut City (BNC) board with an NPCM845 BMC.

Use with: --variablefile data/BNC.py

The sensor list is the set of sensors that BNC exposes under
/redfish/v1/Chassis/BNC_Baseboard/Sensors, grouped by ReadingType.
The four utilization_* sensors (CUPS index and host PCIe bandwidth) are
left out: they report no reading on this board yet.
"""

OPENBMC_MODEL = "BNC"
PLATFORM_ARCH_TYPE = "x86"
REDFISH_SUPPORT_TRANS_STATE = 1

MANAGER_ID = "bmc"
SYSTEM_ID = "system"
CHASSIS_ID = "BNC_Baseboard"

# The host is not powered off before firmware inventory tests: power off
# is not reliable on BNC and the inventory does not depend on host state.
HOST_POWER_OFF_IN_SETUP = 0

# Firmware inventory entries that are BMC images and can be updated through
# Redfish. CPLD, BIOS and RoT entries are reported read-only on BNC.
BMC_FW_INVENTORY_IDS = ["bmc_active"]

# Intel feature tests (oem/intel): the CPU exposes 4 MCTP endpoints on the
# I3C management bus.
MCTP_I3C_MIN_ENDPOINTS = 4

redfish_sensor_info_map = {
    "BNC": {
        "Current": [
            "current_CPU1_North_VR_Output_Current",
            "current_CPU1_PVCCA_EHV_Input_Current",
            "current_CPU1_PVCCA_EHV_Output_Current",
            "current_CPU1_PVCCD0_Input_Current",
            "current_CPU1_PVCCD0_Output_Current",
            "current_CPU1_PVCCD1_Input_Current",
            "current_CPU1_PVCCD1_Output_Current",
            "current_CPU1_PVCCFA_EHV_FIVRA_Input_Current",
            "current_CPU1_PVCCFA_EHV_FIVRA_Output_Current",
            "current_CPU1_PVCCINFAON_Input_Current",
            "current_CPU1_PVCCINFAON_Output_Current",
            "current_CPU1_PVNN_Input_Current",
            "current_CPU1_PVNN_Output_Current",
            "current_CPU1_South_VR_Output_Current",
            "current_CPU1_VCCIN_Output_Current",
            "current_CPU1_VNN_EHV_Output_Current",
            "current_DCSCM_OCP_12V_Output_Current",
            "current_PCIe_12V_Output_Current",
            "current_PSU1_Input_Current",
            "current_PSU1_Output_Current",
            "current_PSU2_Input_Current",
            "current_PSU2_Output_Current",
            "current_System_Fans_SE_12V_Output_Current",
            "current_System_Fans_SW_12V_Output_Current",
        ],
        "EnergyJoules": [
            "energy_Cpu_Energy_CPU1",
            "energy_Dimm_Energy_CPU1",
            "energy_Platform_Energy_CPU1",
        ],
        "Percent": [
            "fanpwm_Pwm_11_12",
            "fanpwm_Pwm_1_2",
            "fanpwm_Pwm_3_4",
            "fanpwm_Pwm_5_6",
            "fanpwm_Pwm_7_8",
            "fanpwm_Pwm_9_10",
            "fanpwm_Pwm_PSU1_Fan_1",
            "fanpwm_Pwm_PSU1_Fan_2",
            "fanpwm_Pwm_PSU2_Fan_1",
            "fanpwm_Pwm_PSU2_Fan_2",
            "utilization_AverageHostCpuUtilization",
            "utilization_AverageHostMemoryBandwidthUtilization",
            "utilization_HostCpuUtilization",
            "utilization_HostMemoryBandwidthUtilization",
        ],
        "Power": [
            "power_CPU1_North_VR_Input_Power",
            "power_CPU1_PVCCA_EHV_Input_Power",
            "power_CPU1_PVCCA_EHV_Output_Power",
            "power_CPU1_PVCCD0_Input_Power",
            "power_CPU1_PVCCD0_Output_Power",
            "power_CPU1_PVCCD1_Input_Power",
            "power_CPU1_PVCCD1_Output_Power",
            "power_CPU1_PVCCFA_EHV_FIVRA_Input_Power",
            "power_CPU1_PVCCFA_EHV_FIVRA_Output_Power",
            "power_CPU1_PVCCINFAON_Input_Power",
            "power_CPU1_PVCCINFAON_Output_Power",
            "power_CPU1_PVNN_Input_Power",
            "power_CPU1_PVNN_Output_Power",
            "power_CPU1_South_VR_Input_Power",
            "power_CPU1_VCCIN_Input_Power",
            "power_CPU1_VCCIN_Output_Power",
            "power_CPU1_VNN_EHV_Input_Power",
            "power_Cpu_Power_Average_CPU1",
            "power_Cpu_Power_Cap_CPU1",
            "power_DCSCM_OCP_12V_Input_Power",
            "power_Dimm_Power_Average_CPU1",
            "power_Dimm_Power_Cap_CPU1",
            "power_PCIe_12V_Input_Power",
            "power_PSU1_Input_Power",
            "power_PSU1_Output_Power",
            "power_PSU2_Input_Power",
            "power_PSU2_Output_Power",
            "power_Platform_Power_Average_CPU1",
            "power_Platform_Power_Cap_CPU1",
            "power_System_Fans_SE_12V_Output_Power",
            "power_System_Fans_SW_12V_Output_Power",
        ],
        "Rotational": [
            "fantach_Fan_1",
            "fantach_Fan_10",
            "fantach_Fan_11",
            "fantach_Fan_12",
            "fantach_Fan_2",
            "fantach_Fan_3",
            "fantach_Fan_4",
            "fantach_Fan_5",
            "fantach_Fan_6",
            "fantach_Fan_7",
            "fantach_Fan_8",
            "fantach_Fan_9",
            "fantach_PSU1_Fan_Speed_1",
            "fantach_PSU1_Fan_Speed_2",
            "fantach_PSU2_Fan_Speed_1",
            "fantach_PSU2_Fan_Speed_2",
        ],
        "Temperature": [
            "temperature_BMC_Temp",
            "temperature_CPU1_PVCCA_Controller_Temp",
            "temperature_CPU1_PVCCA_EHV_Temperature",
            "temperature_CPU1_PVCCD0_Temperature",
            "temperature_CPU1_PVCCFA_Controller_Temp",
            "temperature_CPU1_PVCCFA_EHV_FIVRA_Temperature",
            "temperature_CPU1_VCCIN_Temperature",
            "temperature_DIMM_A1_CPU1",
            "temperature_DIMM_A2_CPU1",
            "temperature_DTS_CPU1",
            "temperature_Die_CPU1",
            "temperature_Inlet_BRD_Temp",
            "temperature_Left_DIMM_Bank_Temp",
            "temperature_Left_Mid_Board_Temp",
            "temperature_Left_Rear_Board_Temp",
            "temperature_PSU1_Temperature",
            "temperature_PSU2_Temperature",
            "temperature_Right_DIMM_Bank_Temp",
            "temperature_Right_Mid_Board_Temp",
            "temperature_Right_Rear_Board_Temp",
        ],
        "Voltage": [
            "voltage_CPU1_North_VR_Input_Voltage",
            "voltage_CPU1_PVCCA_EHV_Input_Voltage",
            "voltage_CPU1_PVCCA_EHV_Output_Voltage",
            "voltage_CPU1_PVCCD0_Output_Voltage",
            "voltage_CPU1_PVCCD1_Output_Voltage",
            "voltage_CPU1_PVCCD_Input_Voltage",
            "voltage_CPU1_PVCCFA_EHV_FIVRA_Input_Voltage",
            "voltage_CPU1_PVCCFA_EHV_FIVRA_Output_Voltage",
            "voltage_CPU1_PVCCINFAON_Output_Voltage",
            "voltage_CPU1_PVNN_Output_Voltage",
            "voltage_CPU1_South_VR_Input_Voltage",
            "voltage_CPU1_VNN_EHV_Input_Voltage",
            "voltage_DCSCM_OCP_12V_Input_Voltage",
            "voltage_P12V_AUX",
            "voltage_P1V8_AUX",
            "voltage_P3V3_AUX",
            "voltage_PCIe_12V_Input_Voltage",
            "voltage_PSU1_Input_Voltage",
            "voltage_PSU2_Input_Voltage",
            "voltage_PVCCD0_HV_CPU0",
            "voltage_PVCCD1_HV_CPU0",
            "voltage_PVCCFA_EHV_CPU0",
            "voltage_PVCCFA_EHV_FIVRA_CPU0",
            "voltage_PVCCINFAON_CPU0",
            "voltage_PVCCIN_CPU0",
            "voltage_PVNN_MAIN_CPU0",
            "voltage_System_Fans_SE_12V_Output_Voltage",
            "voltage_System_Fans_SW_12V_Output_Voltage",
        ],
    },
}
