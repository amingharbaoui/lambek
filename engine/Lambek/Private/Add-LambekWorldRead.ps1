function Add-LambekWorldRead {
    # A fact of the world read for the message being answered, as Lambek writes it in its logic
    # ("wikidata(Q45, P36, Q597)"): the same in every language
    param([string] $Core)

    if (-not $Core) { return }
    if ($null -eq $script:WorldReads) { $script:WorldReads = [System.Collections.Generic.List[string]]::new() }
    $script:WorldReads.Add($Core)
}
