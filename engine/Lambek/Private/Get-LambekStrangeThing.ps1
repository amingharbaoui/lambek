function Get-LambekStrangeThing {
    # The noun an order acts on, as it is said, when it names no file as far as Lambek learned (at least three pages,
    # a path on less than a third of them) while the action takes files. Nothing when a pack knows the noun, when it was
    # met too little, or when the own command of the action says it ("List items in the current directory")
    [CmdletBinding()]
    [OutputType([string])]
    param(
        [Parameter(Mandatory)]
        [pscustomobject] $Request,

        [Parameter(Mandatory)]
        [pscustomobject] $Grammar,

        [Parameter(Mandatory)]
        [hashtable] $Action
    )

    if (@($Action.Parameters | Where-Object { $_.ContainsKey('Entities') -and 'path' -in @($_.Entities) }).Count -eq 0) { return }
    $noun = Get-LambekOrderNoun -Text "$($Request.Original)" -Language $Request.Language
    if (-not $noun) { return }
    $form = ConvertTo-LambekNormalizedText -Text $noun.Form
    if (@($Grammar.Assignment | Where-Object { $_.Word -in $form, $noun.Lemma }).Count -gt 0) { return }
    $thing = Get-LambekThing -Language $Request.Language -Noun $noun.Lemma
    if ($thing -and $thing.Pages -ge 3 -and 3 * $thing.Share -lt 1 -and $Action.Id -notin $thing.Actions) { return $noun.Form }
}
