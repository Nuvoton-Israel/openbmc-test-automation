#!/usr/bin/env python3

r"""
Variables for the Intel BHS Avenue City (AVC) CRB with an NPCM845 BMC.

Use with: --variablefile data/AVC.py

AVC has two CPUs. Each CPU has its own I3C target for PECI over I3C and
its own MCTP over I3C binding.
"""

OPENBMC_MODEL = "AVC"
PLATFORM_ARCH_TYPE = "x86"
REDFISH_SUPPORT_TRANS_STATE = 1

MANAGER_ID = "bmc"
SYSTEM_ID = "system"
# The sensors and power supplies are under the baseboard chassis.
CHASSIS_ID = "AVC_Baseboard"

# Intel feature tests (oem/intel).
PECI_CPU_ADDRESSES = ["0x30", "0x31"]
PECI_I3C_DEVICES = ["/dev/peci-1", "/dev/peci-2"]

MCTP_I3C_SERVICES = [
    "xyz.openbmc_project.MCTP_I3C_MNG_CPU1",
    "xyz.openbmc_project.MCTP_I3C_MNG_CPU2",
]
SPDM_MCTP_SERVICES = MCTP_I3C_SERVICES

CPU_TEMP_SENSORS = [
    "temperature_Die_CPU1",
    "temperature_DTS_CPU1",
    "temperature_Die_CPU2",
    "temperature_DTS_CPU2",
]
DIMM_TEMP_SENSORS = ["temperature_DIMM_A1_CPU1", "temperature_DIMM_A1_CPU2"]
CPU_POWER_SENSORS = [
    "power_Cpu_Power_Average_CPU1",
    "power_Dimm_Power_Average_CPU1",
    "power_Platform_Power_Average_CPU1",
    "power_Cpu_Power_Average_CPU2",
    "power_Dimm_Power_Average_CPU2",
    "power_Platform_Power_Average_CPU2",
]

# One power supply is installed.
PSU_COUNT = 1
