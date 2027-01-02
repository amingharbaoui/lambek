function Get-LambekPlanThing {
    # The one thing the last step of a plan is about, that "it" may stand for in the next message, with what kind of
    # value it is: the service or the process named, the file or folder just made, or its new name. Nothing for a step
    # about files chosen by their folder (Get-LambekPlanReferent), or when several things are named
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param(
        [Parameter(Mandatory)]
        [pscustomobject] $Plan
    )

    $step = @($Plan.Steps | Where-Object { $_.Action }) | Select-Object -Last 1
    if (-not $step -or -not $step.Parameters) { return }
    $said = $step.Parameters
    $action = (Get-LambekAction -Id $step.Action).Action
    $effect = @($action['Effect'])

    # A thing made has the place it was made in, a thing renamed the place it had
    if ('exists' -in $effect) {
        $made = ''
        if ($said.Contains('Path')) { $made = "$(Format-LambekValue -Value $said['Path'])" }
        elseif ($said.Contains('Parent') -and $said.Contains('Name')) { $made = (Format-LambekValue -Value $said['Parent']).TrimEnd('\', '/') + $(if ("$($said['Parent'])" -match '/') { '/' } else { '\' }) + (Format-LambekValue -Value $said['Name']) }
        if ($made) { [pscustomobject]@{ Type = 'path'; Value = $made } }
        return
    }
    if ('renamed' -in $effect) {
        if (-not $said.Contains('Name') -or -not $said.Contains('NewName')) { return }
        $old = "$(Format-LambekValue -Value $said['Name'])"
        $new = "$(Format-LambekValue -Value $said['NewName'])"
        $folder = [regex]::Match($old, '^.*[\\/]').Value
        [pscustomobject]@{ Type = $(if ($folder) { 'path' } else { 'filename' }); Value = "$folder$new" }
        return
    }

    # (a kind of thing only its pack names: a service, a process; a path or a quoted text may be anything)
    $common = 'path', 'filename', 'called', 'quoted', 'extension', 'number', 'order', 'size', 'duration'
    $things = @(foreach ($parameter in $action.Parameters) {
            if (-not $said.Contains($parameter.Name)) { continue }
            $type = @($parameter['Entities'] | Where-Object { $_ -and $_ -notin $common })
            if ($type.Count -eq 1 -and @($said[$parameter.Name]).Count -eq 1) { [pscustomobject]@{ Type = $type[0]; Value = "$(Format-LambekValue -Value $said[$parameter.Name])" } }
        })
    if ($things.Count -eq 1) { $things[0] }
}
