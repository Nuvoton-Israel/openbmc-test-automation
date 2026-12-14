*** Settings ***
Documentation    Verify the host serial console (Serial over LAN): the
...              Redfish SerialConsole settings, the console server for each
...              host UART, the console client connection and that the BMC
...              records the host console output.

Resource         intel_utils.resource
Resource         ../../lib/bmc_redfish_resource.robot
Resource         ../../lib/openbmc_ffdc.robot

Suite Setup      Redfish.Login
Suite Teardown   Run Keyword And Ignore Error  Redfish.Logout
Test Teardown    FFDC On Test Case Fail

Test Tags        Intel_Host_Console

*** Variables ***

@{CONSOLE_UARTS}       ttyS1  ttyS2
${CONSOLE_ID}          default
${CONSOLE_LOG}         /var/log/obmc-console-ttys1.log

*** Test Cases ***

Verify Redfish Serial Console Is Enabled
    [Documentation]  Verify Redfish reports the serial console as enabled
    ...              over SSH and IPMI.
    [Tags]  Verify_Redfish_Serial_Console_Is_Enabled

    ${console}=  Redfish.Get Attribute  /redfish/v1/Managers/bmc  SerialConsole
    Log  Serial console: ${console}
    Should Be True  ${console}[ServiceEnabled]
    List Should Contain Value  ${console}[ConnectTypesSupported]  SSH
    List Should Contain Value  ${console}[ConnectTypesSupported]  IPMI


Verify Console Servers Are Running
    [Documentation]  Verify a console server runs for each host UART.
    [Tags]  Verify_Console_Servers_Are_Running

    FOR  ${uart}  IN  @{CONSOLE_UARTS}
        ${stdout}  ${stderr}  ${rc}=  BMC Execute Command
        ...  systemctl is-active obmc-console@${uart}
        Should Be Equal  ${stdout.strip()}  active  msg=obmc-console@${uart} is not active
    END


Verify Console Client Connects
    [Documentation]  Verify the console client can attach to the host console.
    [Tags]  Verify_Console_Client_Connects

    ${stdout}  ${stderr}  ${rc}=  BMC Execute Command
    ...  (printf '\\r'; sleep 2) | timeout 5 obmc-console-client -i ${CONSOLE_ID}; echo rc=$?
    ...  ignore_err=1
    Log  ${stdout}
    # timeout returns 124 when the client was still connected after 5 s.
    Should Match Regexp  ${stdout}  rc=(0|124)$  msg=The console client could not connect


Verify BMC Records Host Console Output
    [Documentation]  Verify the BMC console log has host output, which shows
    ...              the host UART is routed to the BMC.
    [Tags]  Verify_BMC_Records_Host_Console_Output

    ${stdout}  ${stderr}  ${rc}=  BMC Execute Command  wc -c < ${CONSOLE_LOG}
    Log  ${CONSOLE_LOG}: ${stdout.strip()} bytes
    Should Be True  ${stdout.strip()} > 0  msg=No host console output was recorded
