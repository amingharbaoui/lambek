function Add-LambekFactOwner {
    # The fact that made a name sure ("Folklore est un album de Taylor Swift"), read as the others are
    param([object] $Mention, [string] $Language, [hashtable] $Facts, [string[]] $Words)

    if (-not $Mention.PSObject.Properties['Owner'] -or -not $Mention.Owner) { return $true }
    $candidate = [pscustomobject]@{ Relation = $Mention.Relation; Mention = [pscustomobject]@{ Name = $Mention.Name; Length = $Mention.Length; Surname = $false }; Start = $Mention.Start; Things = @($Mention.Things); Object = $null; Inverse = $false }
    $said = Get-LambekFactReply -Candidate $candidate -Base (Get-LambekFactBase) -Facts $Facts -Language $Language -Words $Words
    if (-not $said) { return $false }
    $null = Add-LambekFactRead -Text $said.Reply -Language $Language -Core $said.Core -Thing @($Mention.Things)[0].Id -Property "$($Mention.Relation['Property'])" -Bare $said.Bare
    return $true
}
