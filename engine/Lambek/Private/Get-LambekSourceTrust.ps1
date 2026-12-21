function Get-LambekSourceTrust {
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param(
        # One thing an answer rests on, as Get-LambekProofSource gives it (Kind, Name)
        [Parameter(Mandatory)]
        [object] $Source
    )

    # How sure a thing an answer rests on is. What the user told is what the answer is about (Lambek reasons in the
    # user's world, it does not say the world is so), a calculation is worked out again by the checker, and what is
    # assumed is the user's own "what if" or what the answer itself says is only supposed: none of these is a witness
    # that can be wrong about the world. Any other source (Wikidata, a dictionary, the words themselves) is as sure as
    # it was right on the calibration splits of the benches (Data/trust.json, made by tools/Measure-LambekSourceTrust.ps1),
    # smoothed by Laplace, (right + 1) / (checked + 2): never sure with few checks, one half when never checked
    if ($null -eq $script:SourceTrust) {
        $measured = @{}
        $path = Join-Path $PSScriptRoot '../Data/trust.json'
        if (Test-Path -LiteralPath $path -PathType Leaf) {
            foreach ($row in @((Get-Content -LiteralPath $path -Raw -Encoding utf8 | ConvertFrom-Json).Sources)) {
                # (each source by its name, and all the sources of one kind together, for a name never checked)
                foreach ($key in @("$($row.Kind)|$($row.Name)", "$($row.Kind)|*")) {
                    if (-not $measured.ContainsKey($key)) { $measured[$key] = [pscustomobject]@{ Right = 0; Wrong = 0 } }
                    $measured[$key].Right += [int] $row.Right
                    $measured[$key].Wrong += [int] $row.Wrong
                }
            }
        }
        $script:SourceTrust = $measured
    }

    $kind = "$($Source.Kind)"
    $name = $(if ($Source.PSObject.Properties['Name']) { "$($Source.Name)" } else { '' })
    if ($kind -in 'told', 'calculation', 'assumed') {
        return [pscustomobject]@{ Kind = $kind; Name = $name; Given = $true; Right = 0; Checked = 0; Trust = 1.0 }
    }
    $row = $script:SourceTrust["$kind|$name"]
    if (-not $row) { $row = $script:SourceTrust["$kind|*"] }
    $right = $(if ($row) { $row.Right } else { 0 })
    $checked = $(if ($row) { $row.Right + $row.Wrong } else { 0 })
    [pscustomobject]@{ Kind = $kind; Name = $name; Given = $false; Right = $right; Checked = $checked; Trust = ($right + 1.0) / ($checked + 2.0) }
}
