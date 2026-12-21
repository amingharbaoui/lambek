function Format-LambekWeakestLink {
    [CmdletBinding()]
    [OutputType([string])]
    param(
        # The weakest link of an answer (Get-LambekProofTrust)
        [Parameter(Mandatory)]
        [object] $Weakest,

        # Dialogue.Say of the language
        [Parameter(Mandatory)]
        [System.Collections.IDictionary] $Say,

        # The template, which takes the source, then how many times it was right and checked
        [Parameter(Mandatory)]
        [string] $Template
    )

    # The source said as a language says it ("ce que dit Wikidata"), with the times it was right when it was checked
    $kind = "$($Weakest.Kind)"
    $key = 'Trust' + $kind.Substring(0, 1).ToUpperInvariant() + $kind.Substring(1)
    $named = $(if ($Say.Contains($key) -and $Say[$key]) { $Say[$key] -f $Weakest.Name } else { "$($Weakest.Name)" })
    if (-not $named) { $named = $kind }
    $form = $Template
    if ($Weakest.Checked -eq 0 -and $Say.Contains("$($Template)Unchecked")) { $form = "$($Template)Unchecked" }
    if (-not $Say.Contains($form) -or -not $Say[$form]) { return '' }
    return ($Say[$form] -f $named, $Weakest.Right, $Weakest.Checked)
}
