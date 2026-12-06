Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

Import-Module (Join-Path $PSScriptRoot 'ApcDeck.psm1') -Force -DisableNameChecking

$profileMap = Load-ApcProfile
# A blocked UI must leave the WinMM callback non-blocking and memory bounded.
$queue = [GoodCube.ApcDeck.NativeBridge]::EventQueue
$event = [GoodCube.ApcDeck.MidiEventRecord]::new()
if ($queue.BoundedCapacity -ne 512) { throw 'Unexpected MIDI backlog capacity.' }
for ($i = 0; $i -lt 512; $i++) {
    if (-not $queue.TryAdd($event)) { throw 'MIDI queue rejected an event below its limit.' }
}
if ($queue.TryAdd($event)) { throw 'MIDI queue exceeded its bound.' }
while ($queue.TryTake([ref]$event)) { }
if ($profileMap.Count -ne 90) {
    throw "Expected 90 controls in default APC Key 25 profile, got $($profileMap.Count)."
}
foreach ($tid in @('Trans_91', 'Trans_93', 'Trans_98')) {
    if (-not $profileMap.ContainsKey($tid)) {
        throw "Expected physical transport/shift control $tid in default profile."
    }
}

# 1. Verify knob zero-out & full-scale deadzone clamping
if ((Convert-MidiCcToScalar 0) -ne 0.0 -or (Convert-MidiCcToScalar 1) -ne 0.0) {
    throw 'Expected CC 0 and CC 1 to clamp cleanly to 0.0 (0% zeroed out).'
}
if ((Convert-MidiCcToScalar 126) -ne 1.0 -or (Convert-MidiCcToScalar 127) -ne 1.0) {
    throw 'Expected CC 126 and CC 127 to clamp cleanly to 1.0 (100%).'
}
$mid = Convert-MidiCcToScalar 64
if ($mid -lt 0.49 -or $mid -gt 0.52) {
    throw "Unexpected midpoint scalar for CC 64: $mid"
}

# 2. Verify hotkey chord parser
$chord1 = Parse-HotkeyChord 'Alt+Q'
if (-not $chord1 -or $chord1.Modifiers.Count -ne 1 -or $chord1.Modifiers[0] -ne 0x12 -or $chord1.MainKey -ne 81) {
    throw 'Alt+Q hotkey parse failed.'
}
$chord2 = Parse-HotkeyChord 'Ctrl+Shift+M'
if (-not $chord2 -or $chord2.Modifiers.Count -ne 2 -or $chord2.MainKey -ne 77) {
    throw 'Ctrl+Shift+M hotkey parse failed.'
}
$chord3 = Parse-HotkeyChord 'F13'
if (-not $chord3 -or $chord3.Modifiers.Count -ne 0 -or $chord3.MainKey -ne 0x7C) {
    throw 'F13 hotkey parse failed.'
}

# Reset must restore the daily controls, with no accidental global gain assignment.
$defaults = @(New-DefaultApcProfile)
$expectedPads = @{
    Pad_32='PeripheralCenter|G560'; Pad_33='PeripheralCenter|Logi'; Pad_34='PeripheralCenter|Naim'; Pad_39='PeripheralCenter|Loadout'
    Pad_24='MediaKey|VolumeDown'; Pad_25='MediaKey|VolumeMute'; Pad_26='MediaKey|VolumeUp'; Pad_31='PeripheralCenter|MicMute'
}
foreach ($pad in $defaults | Where-Object ControlKind -eq 'Pad') {
    if ($expectedPads.ContainsKey($pad.ControlId)) {
        if ("$($pad.ActionType)|$($pad.Target)" -ne $expectedPads[$pad.ControlId]) { throw "Incorrect daily pad $($pad.ControlId)" }
    } elseif ($pad.ActionType -ne 'None' -or $pad.LedColor -ne 'Off') { throw "Unexpected active pad $($pad.ControlId)" }
}
if ($defaults.Count -ne 90 -or @($defaults | Where-Object ActionType -eq 'BalanceAll').Count) { throw 'Unsafe factory layout.' }

# LED behavior is independent of the current eight-pad layout.
$ledFixtureMap = @{
    Pad_32 = [pscustomobject]@{ActionType='SetDefaultDevice';Target='dev1'}
    Pad_33 = [pscustomobject]@{ActionType='SetDefaultDevice';Target='dev2'}
    Pad_26 = [pscustomobject]@{ActionType='MuteToggle';Target='dev2'}
    Pad_20 = [pscustomobject]@{ActionType='EndpointEnableToggle';Target='dev3'}
    Pad_8 = [pscustomobject]@{ActionType='BluetoothConnect';Target='bt1'}
    Pad_9 = [pscustomobject]@{ActionType='BluetoothConnect';Target='bt2'}
}
$fakeAudio = @(
    [pscustomobject]@{ ID='dev1'; FriendlyName='Fixture speaker A (Realtek)'; Flow='Render'; State='Active'; IsDefault=$true; VolumePct=75; Muted=$false },
    [pscustomobject]@{ ID='dev2'; FriendlyName='Fixture speaker B (Realtek)'; Flow='Render'; State='Active'; IsDefault=$false; VolumePct=65; Muted=$true },
    [pscustomobject]@{ ID='dev3'; FriendlyName='META_VR (Oculus)'; Flow='Render'; State='Disabled'; IsDefault=$false; VolumePct=$null; Muted=$false }
)
$fakeBt = @(
    [pscustomobject]@{ Name='RB Meta 00YS'; DeviceId='bt1'; Status='Connected' },
    [pscustomobject]@{ Name='RB Meta 01JY'; DeviceId='bt2'; Status='Disconnected' }
)

if ((Get-PadLedVelocity -Mapping $ledFixtureMap['Pad_32'] -AudioSnapshot $fakeAudio -BtSnapshot $fakeBt) -ne 1) {
    throw 'Expected active default device pad (Pad_32) LED velocity to be 1 (Solid Green).'
}
if ((Get-PadLedVelocity -Mapping $ledFixtureMap['Pad_33'] -AudioSnapshot $fakeAudio -BtSnapshot $fakeBt) -ne 5) {
    throw 'Expected standby device pad (Pad_33) LED velocity to be 5 (Solid Amber).'
}
if ((Get-PadLedVelocity -Mapping $ledFixtureMap['Pad_26'] -AudioSnapshot $fakeAudio -BtSnapshot $fakeBt) -ne 3) {
    throw 'Expected muted device pad (Pad_26) LED velocity to be 3 (Solid Red).'
}
if ((Get-PadLedVelocity -Mapping $ledFixtureMap['Pad_20'] -AudioSnapshot $fakeAudio -BtSnapshot $fakeBt) -ne 3) {
    throw 'Expected disabled endpoint pad (Pad_20) LED velocity to be 3 (Solid Red).'
}
if ((Get-PadLedVelocity -Mapping $ledFixtureMap['Pad_8'] -AudioSnapshot $fakeAudio -BtSnapshot $fakeBt) -ne 1) {
    throw 'Expected connected Bluetooth pad (Pad_8) LED velocity to be 1 (Solid Green).'
}
if ((Get-PadLedVelocity -Mapping $ledFixtureMap['Pad_9'] -AudioSnapshot $fakeAudio -BtSnapshot $fakeBt) -ne 3) {
    throw 'Expected disconnected Bluetooth pad (Pad_9) LED velocity to be 3 (Solid Red).'
}

# Custom LED override check (BlinkGreen = 2, BlinkRed = 4, BlinkAmber = 6)
$customPad = [pscustomobject]@{
    ControlId='Pad_32'; ControlKind='Pad'; Channel=0; Code=32; Label='TEST'
    ActionType='SetDefaultDevice'; Target='Fixture speaker A'; SecondaryTarget=''
    LedColor='BlinkGreen'; OffLedColor='BlinkAmber'
}
if ((Get-PadLedVelocity -Mapping $customPad -AudioSnapshot $fakeAudio -BtSnapshot $fakeBt) -ne 2) {
    throw 'Expected custom BlinkGreen active override to return velocity 2.'
}
$customStandby = [pscustomobject]@{
    ControlId='Pad_33'; ControlKind='Pad'; Channel=0; Code=33; Label='TEST2'
    ActionType='SetDefaultDevice'; Target='Fixture speaker B'; SecondaryTarget=''
    LedColor='BlinkGreen'; OffLedColor='BlinkAmber'
}
if ((Get-PadLedVelocity -Mapping $customStandby -AudioSnapshot $fakeAudio -BtSnapshot $fakeBt) -ne 6) {
    throw 'Expected custom BlinkAmber standby override to return velocity 6.'
}

# Verify audio dispatch precedes inspector work without changing real volumes.
& pwsh.exe -NoLogo -NoProfile -File (Join-Path $PSScriptRoot 'Test-ApcKnobDispatch.ps1')
if ($LASTEXITCODE -ne 0) { throw 'Knob dispatch regression test failed.' }

& pwsh.exe -NoLogo -NoProfile -File (Join-Path $PSScriptRoot 'Test-ApcLiveState.ps1')
if ($LASTEXITCODE -ne 0) { throw 'Live state cache regression test failed.' }

# Exercise real inspector controls in an isolated process with recording sinks.
& pwsh.exe -NoLogo -NoProfile -File (Join-Path $PSScriptRoot 'Test-ApcAppVolume.ps1')
if ($LASTEXITCODE -ne 0) { throw 'App volume regression test failed.' }

& pwsh.exe -NoLogo -NoProfile -File (Join-Path $PSScriptRoot 'Test-ApcInspector.ps1')
if ($LASTEXITCODE -ne 0) { throw 'Inspector regression test failed.' }

# 4. Verify live snapshot mode
# The compiled HUD is a native apphost. Exercise its shared sender without posting a window message.
if (Test-Path (Join-Path (Split-Path $PSScriptRoot) 'peripheral-center\DeckCommands.cs')) {
    try {
        Invoke-ApcAction ([pscustomobject]@{ ActionType='PeripheralCenter'; Target='InvalidCommand' })
        throw 'Unknown HUD command was accepted.'
    } catch {
        if ($_.Exception.Message -ne 'Installed Peripheral Center does not support InvalidCommand.') { throw }
    }
    foreach ($command in Get-PeripheralCenterCommands) {
        if (-not [DeckCommands]::Valid($command)) { throw "HUD sender rejected $command." }
    }
}

$snapJson = & pwsh.exe -NoLogo -NoProfile -File (Join-Path $PSScriptRoot 'Open-ApcDeck.ps1') -Mode Snapshot
$snap = $snapJson | ConvertFrom-Json
if ($snap.ControlCount -ne 90) {
    throw "Snapshot reported unexpected ControlCount: $($snap.ControlCount)"
}

# 5. Verify native WinForms UI window rendering, MIDI connection & knob sweep latency gate (< 500 ms across 8 knobs)
$smokeOut = & pwsh.exe -NoLogo -NoProfile -STA -File (Join-Path $PSScriptRoot 'Open-ApcDeck.ps1') -SmokeTestUi
if ($smokeOut -notmatch 'SMOKE_UI_OK:\s+Handle=\d+\s+Visible=True\s+KnobSweepMs=([0-9.]+)') {
    throw "Native WinForms UI smoke test failed: $smokeOut"
}
$knobSweepMs = [double]$Matches[1]
if ($knobSweepMs -gt 500.0) {
    throw "Knob sweep latency regression detected: ${knobSweepMs}ms exceeds 500ms budget across 8 knobs."
}

Write-Output "PASS: ApcDeck verified (Controls=$($snap.ControlCount), MidiIn=$($snap.MidiInIndex), MidiOut=$($snap.MidiOutIndex), AudioEndpoints=$($snap.AudioDevices.Count), BluetoothPaired=$($snap.Bluetooth.Count), KnobSweepMs=$knobSweepMs, UI=Visible)"
