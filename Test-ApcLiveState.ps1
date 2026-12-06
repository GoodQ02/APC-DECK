Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'
# Exercise the real snapshot/resolver cache lifecycle using in-memory COM substitutes.
# This fresh process neither discovers endpoints nor writes audio.
class DisposableAudioFixture : System.IDisposable {
    [string]$ID
    [string]$FriendlyName
    [string]$State = 'Active'
    [string]$Flow = 'Render'
    [object]$AudioEndpointVolume = @{MasterVolumeLevelScalar=0.3; Mute=$false}
    [int]$DisposeCount
    DisposableAudioFixture([string]$id) { $this.ID = $id; $this.FriendlyName = $id }
    [void]Dispose() { $this.DisposeCount++ }
}
$module = Import-Module (Join-Path $PSScriptRoot 'ApcDeck.psm1') -Force -DisableNameChecking -PassThru
& $module {
    $missingMute = [pscustomobject]@{ ActionType='MuteToggle'; Target='@DefaultRender'; LedColor='Auto'; OffLedColor='Auto' }
    if ((Get-PadLedVelocity -Mapping $missingMute -AudioSnapshot @() -BtSnapshot @()) -ne 0) { throw 'Missing mute endpoint did not clear its LED.' }
    $script:FixtureEndpoints = @(
        [pscustomobject]@{ID='a'; FriendlyName='Fixture A'; State='Active'; Flow='Render'; AudioEndpointVolume=[pscustomobject]@{MasterVolumeLevelScalar=0.42; Mute=$false}},
        [pscustomobject]@{ID='b'; FriendlyName='Fixture B'; State='Active'; Flow='Render'; AudioEndpointVolume=[pscustomobject]@{MasterVolumeLevelScalar=0.65; Mute=$false}}
    )
    foreach ($flow in @('Render','Capture')) {
        $ep = $script:FixtureEndpoints[0].PSObject.Copy()
        $ep.ID = "headset-$flow"
        $ep.Flow = $flow
        $ep.FriendlyName = 'Shared headset'
        $script:FixtureEndpoints += $ep
    }
    $script:FixtureDefault = $script:FixtureEndpoints[0]
    $script:FixtureEnumerator = [pscustomobject]@{}
    $script:FixtureEnumerator | Add-Member ScriptMethod GetDefaultAudioEndpoint {
        param($flow, $role)
        if ($flow.ToString() -eq 'Render') { return $script:FixtureDefault }
        throw 'No capture endpoint in fixture'
    }
    $script:FixtureEnumerator | Add-Member ScriptMethod EnumerateAudioEndPoints {
        param($flow, $state)
        @($script:FixtureEndpoints | Where-Object Flow -eq $flow.ToString())
    }
    function script:Get-SharedEnumerator { $script:FixtureEnumerator }
    $null = Get-AudioEndpointsSnapshot
    foreach ($flow in @('Capture','Render')) {
        foreach ($cached in @($false,$true)) {
            $ep = Resolve-AudioEndpoint "[$flow] Shared headset" -UseCache:$cached
            if ($ep.ID -ne "headset-$flow") { throw "Wrong $flow endpoint (cached=$cached)." }
        }
    }
    if ((Resolve-AudioEndpoint '@DefaultRender' -UseCache).ID -ne 'a') { throw 'Initial default incorrect.' }
    $null = Resolve-AudioEndpoint 'Future endpoint' -UseCache
    $script:FixtureDefault = $script:FixtureEndpoints[1]
    $snapshot = @(Get-AudioEndpointsSnapshot)
    if ((Resolve-AudioEndpoint '@DefaultRender' -UseCache).ID -ne 'b') { throw 'Default resolver retained stale cached endpoint.' }
    if ($script:NegativeEndpointCache.Count -ne 0) { throw 'Fresh snapshot retained negative lookup cache.' }
    if (($snapshot | Where-Object IsDefault).VolumePct -ne 65) { throw 'Snapshot did not follow default switch.' }
    $retired = [DisposableAudioFixture]::new('retired')
    $shared = [DisposableAudioFixture]::new('shared')
    $script:FixtureDefault = $retired
    $script:FixtureEndpoints = @($retired, $shared)
    $null = Get-AudioEndpointsSnapshot
    $null = Resolve-AudioEndpoint 'shared' -UseCache
    $script:FixtureDefault = $shared
    $script:FixtureEndpoints = @($shared)
    $null = Get-AudioEndpointsSnapshot
    if ($retired.DisposeCount -ne 1 -or $shared.DisposeCount -ne 0) { throw 'Snapshot retired an aliased or retained wrapper incorrectly.' }
    $partial = [DisposableAudioFixture]::new('partial')
    $script:FixtureDefault = $partial
    $script:FixtureEndpoints = @($partial,$shared)
    $script:FixtureEnumerator | Add-Member -Force ScriptMethod EnumerateAudioEndPoints {
        param($flow, $state)
        if ($flow.ToString() -eq 'Capture') { throw 'Injected capture enumeration failure' }
        return $script:FixtureEndpoints
    }
    try { $null = Get-AudioEndpointsSnapshot; throw 'Expected capture enumeration failure.' }
    catch { if ($_.Exception.Message -notlike '*Injected capture enumeration failure*') { throw } }
    if ($partial.DisposeCount -ne 1 -or $shared.DisposeCount -ne 0 -or (Resolve-AudioEndpoint '@DefaultRender' -UseCache).ID -ne 'shared') {
        throw 'Partial refresh leaked a new wrapper or invalidated the working snapshot.'
    }

}
Write-Output 'PASS: Snapshot refresh rebinds cached default endpoints and clears stale negative lookups (no audio writes).'
