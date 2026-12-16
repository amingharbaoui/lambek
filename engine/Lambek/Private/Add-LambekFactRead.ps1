function Add-LambekFactRead {
    # A fact read in Wikidata, put on the board as read, with where it was read and the day of the data; "pourquoi ?"
    # says it
    param([string] $Text, [string] $Language, [string] $Core, [string] $Thing, [string] $Property, [string] $Bare)

    $base = Get-LambekFactBase
    $facts = (Get-LambekLexicon -Language $Language).Facts
    $entry = [pscustomobject]@{ Text = $Text; Form = $Text; Language = $Language; Core = $Core; Told = $base.Day; Source = 'wikidata'; Thing = $Thing; Property = $Property }
    [void] (Get-LambekBoard).Put($entry, 'read', 'wikidata', $base.Day, $Core, $false, $null, $Text, [int[]] @())
    if ($null -eq $script:FactReads) { $script:FactReads = [System.Collections.Generic.List[object]]::new() }
    $script:FactReads.Add([pscustomobject]@{ Source = $facts['Source']; Day = $base.Day; Line = $Bare; Id = $Thing })
    Set-LambekLastProof -Read @($script:FactReads)
    Add-LambekWorldRead -Core $Core
    return $entry
}
