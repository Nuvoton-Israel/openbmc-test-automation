*** Settings ***
Documentation    Verify the BMC virtual media: the media slots, the proxy and
...              legacy (network image) modes and, when an image URL is
...              given, inserting and ejecting a network image.
...
...              Set VM_IMAGE_URL (e.g. -v VM_IMAGE_URL:https://server/x.iso)
...              to run the insert and eject test.

Resource         ../../lib/resource.robot
Resource         ../../lib/bmc_redfish_resource.robot
Resource         ../../lib/openbmc_ffdc.robot
Library          Collections

Suite Setup      Redfish.Login
Suite Teardown   Run Keyword And Ignore Error  Redfish.Logout
Test Teardown    FFDC On Test Case Fail

Test Tags        Intel_Virtual_Media

*** Variables ***

${VM_URI}                /redfish/v1/Managers/bmc/VirtualMedia
${VM_MIN_SLOTS}          2
${VM_IMAGE_URL}          ${EMPTY}
${VM_TRANSFER_PROTOCOL}  HTTPS

*** Test Cases ***

Verify Virtual Media Slots
    [Documentation]  Verify the BMC provides virtual media slots that can
    ...              emulate CD and USB stick media and are not in use.
    [Tags]  Verify_Virtual_Media_Slots

    @{slots}=  Get Virtual Media Slots
    ${count}=  Get Length  ${slots}
    Log  ${count} virtual media slots: ${slots}
    Should Be True  ${count} >= ${VM_MIN_SLOTS}
    FOR  ${slot}  IN  @{slots}
        ${media}=  Redfish.Get Properties  ${VM_URI}/${slot}
        List Should Contain Value  ${media}[MediaTypes]  CD
        Should Not Be True  ${media}[Inserted]  msg=${slot} already has media inserted
    END


Verify Virtual Media Proxy And Legacy Modes
    [Documentation]  Verify there are proxy slots, which stream media from
    ...              the client, and legacy slots, which mount a network
    ...              image with InsertMedia.
    [Tags]  Verify_Virtual_Media_Proxy_And_Legacy_Modes

    ${legacy}=  Get Slots With Action  VirtualMedia.InsertMedia
    ${proxy}=  Get Slots Without Action  VirtualMedia.InsertMedia
    Log  Legacy slots: ${legacy}, proxy slots: ${proxy}
    Should Not Be Empty  ${legacy}  msg=No slot supports InsertMedia
    Should Not Be Empty  ${proxy}  msg=No proxy mode slot


Verify Virtual Media Insert And Eject Network Image
    [Documentation]  Insert a network image into a legacy slot, verify it is
    ...              inserted and connected, then eject it.
    [Tags]  Verify_Virtual_Media_Insert_And_Eject_Network_Image

    Skip If  '${VM_IMAGE_URL}' == '${EMPTY}'  VM_IMAGE_URL is not set
    ${legacy}=  Get Slots With Action  VirtualMedia.InsertMedia
    ${slot}=  Set Variable  ${legacy}[0]
    Redfish.Post  ${VM_URI}/${slot}/Actions/VirtualMedia.InsertMedia
    ...  body={'Image': '${VM_IMAGE_URL}', 'TransferProtocolType': '${VM_TRANSFER_PROTOCOL}', 'Inserted': True, 'WriteProtected': True}
    ...  valid_status_codes=[${HTTP_OK}, ${HTTP_NO_CONTENT}]
    Wait Until Keyword Succeeds  1 min  5 s  Slot Should Be Inserted  ${slot}  ${True}
    Redfish.Post  ${VM_URI}/${slot}/Actions/VirtualMedia.EjectMedia  body={}
    ...  valid_status_codes=[${HTTP_OK}, ${HTTP_NO_CONTENT}]
    Wait Until Keyword Succeeds  1 min  5 s  Slot Should Be Inserted  ${slot}  ${False}
    [Teardown]  Run Keywords
    ...  Run Keyword And Ignore Error  Redfish.Post  ${VM_URI}/${slot}/Actions/VirtualMedia.EjectMedia  body={}
    ...  AND  FFDC On Test Case Fail

*** Keywords ***

Get Virtual Media Slots
    [Documentation]  Return the virtual media slot names.

    ${members}=  Redfish.Get Attribute  ${VM_URI}  Members
    ${slots}=  Evaluate  sorted(m['@odata.id'].split('/')[-1] for m in $members)
    RETURN  ${slots}


Get Slots With Action
    [Documentation]  Return the slots that support an action.
    [Arguments]  ${action}

    # Description of argument(s):
    # action  The action name without "#", e.g. VirtualMedia.InsertMedia.

    @{found}=  Create List
    @{slots}=  Get Virtual Media Slots
    FOR  ${slot}  IN  @{slots}
        ${actions}=  Redfish.Get Attribute  ${VM_URI}/${slot}  Actions
        IF  '#${action}' in $actions  Append To List  ${found}  ${slot}
    END
    RETURN  ${found}


Get Slots Without Action
    [Documentation]  Return the slots that do not support an action.
    [Arguments]  ${action}

    # Description of argument(s):
    # action  The action name without "#".

    @{slots}=  Get Virtual Media Slots
    ${with}=  Get Slots With Action  ${action}
    ${without}=  Evaluate  [s for s in $slots if s not in $with]
    RETURN  ${without}


Slot Should Be Inserted
    [Documentation]  Fail unless the slot inserted state is as expected.
    [Arguments]  ${slot}  ${expected}

    # Description of argument(s):
    # slot      The virtual media slot name.
    # expected  True or False.

    ${inserted}=  Redfish.Get Attribute  ${VM_URI}/${slot}  Inserted
    Should Be Equal  ${inserted}  ${expected}
