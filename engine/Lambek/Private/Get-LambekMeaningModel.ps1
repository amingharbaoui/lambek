function Get-LambekMeaningModel {
    param([string] $Language)

    # Cache: the tensors change only with the packs
    $key = "meaning|$Language"
    if ($script:ActionIndexCache.ContainsKey($key)) { return $script:ActionIndexCache[$key] }

    $model = [LambekMeaning]::new()
    $actions = [System.Collections.Generic.List[string]]::new()
    foreach ($pack in $script:Packs.Values) { foreach ($action in $pack.Actions) { $actions.Add($action.Id) } }
    $model.Space('s', [string[]] $actions.ToArray())

    # The kinds of object each base can name, from the packs ("o": file, folder)
    $sorts = @{}
    foreach ($pack in $script:Packs.Values) {
        if (-not $pack.PSObject.Properties['Sorts'] -or -not $pack.Sorts) { continue }
        foreach ($base in $pack.Sorts.Keys) {
            if (-not $sorts.ContainsKey($base)) { $sorts[$base] = [System.Collections.Generic.SortedSet[string]]::new([System.StringComparer]::Ordinal) }
            foreach ($sort in $pack.Sorts[$base].Keys) { [void] $sorts[$base].Add($sort) }
        }
    }
    foreach ($base in $sorts.Keys) { $model.Space($base, [string[]] @($sorts[$base])) }

    foreach ($pack in $script:Packs.Values) {
        # Every language: a word keeps its tensor whatever the language around it (a verb borrowed from another language)
        foreach ($scope in @('*', $Language) + @($pack.Words.Keys | Where-Object { $_ -notin '*', $Language } | Sort-Object)) {
            if (-not $pack.Words.ContainsKey($scope)) { continue }
            foreach ($word in $pack.Words[$scope].Keys) {
                foreach ($type in @($pack.Words[$scope][$word])) {
                    $simple = @(ConvertFrom-LambekType -Type $type)
                    $tensor = Get-LambekWordTensor -Model $model -Pack $pack -Word $word -Simple $simple
                    if ($tensor) { $model.Word($word, $type, [int[][]] $tensor) }
                }
            }
        }
    }
    $script:ActionIndexCache[$key] = $model
    return $model
}
