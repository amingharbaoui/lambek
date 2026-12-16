function Clear-LambekMcpPack {
    param([string] $Name)

    if ($Name -and $script:Packs.Contains($Name)) {
        $script:Packs.Remove($Name)
        $script:LexiconCache.Clear()
        $script:ActionIndexCache.Clear()
        $script:DomainSenseCache.Clear()
        $script:EntityRules = $null
    }
}
