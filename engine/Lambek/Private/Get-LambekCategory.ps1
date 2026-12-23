function Get-LambekCategory {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [string] $Language
    )

    # The names of the groups in this language ("system": "Systeme"); a group not named there is said by its id
    $groups = $null
    try { $groups = (Get-LambekLexicon -Language $Language).Groups } catch { $groups = $null }
    if (-not $groups) { try { $groups = (Get-LambekLexicon -Language 'en').Groups } catch { $groups = $null } }

    foreach ($pack in $script:Packs.Values) {
        # A pack with neither words nor texts in this language cannot be asked for in it: it is not offered there
        # (words another pack gave it, "listar" because the files pack says it is "list", make it speak no language)
        $joined = $pack.PSObject.Properties['Joined'] -and $Language -in @($pack.Joined.Languages)
        if (-not $pack.Category.ContainsKey($Language) -and (-not ($pack.Words -is [System.Collections.IDictionary] -and $pack.Words.Contains($Language)) -or $joined)) { continue }
        $texts = $null
        if ($pack.Category.ContainsKey($Language)) { $texts = $pack.Category[$Language] }
        elseif ($pack.Category.ContainsKey('en')) { $texts = $pack.Category['en'] }

        $title = $pack.Name
        $summary = $pack.Description
        $examples = @()
        if ($texts) {
            $title = $texts.Title
            $summary = $texts.Summary
            $examples = @($texts.Examples)
        }

        # (packs shown together are said by the name of their group; a pack alone in its group, by its own title)
        $group = $pack.Name
        if ($pack.PSObject.Properties['Group'] -and $pack.Group) { $group = $pack.Group }
        $groupTitle = $title
        if ($groups -and $groups.Contains($group)) { $groupTitle = $groups[$group] }
        elseif ($group -ne $pack.Name) { $groupTitle = $group }
        # (a pack with words in this language but no texts: said by the name of its group there, not by its English title)
        if (-not $pack.Category.ContainsKey($Language) -and $groups -and $groups.Contains($group)) { $title = $groups[$group] }

        [pscustomobject]@{
            Pack       = $pack.Name
            Group      = $group
            GroupTitle = $groupTitle
            Title      = $title
            Summary    = $summary
            Examples   = $examples
            Actions    = @($pack.Actions | ForEach-Object { Get-LambekTitle -Action $_ -Language $Language })
        }
    }
}
