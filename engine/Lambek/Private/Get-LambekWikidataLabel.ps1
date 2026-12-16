function Get-LambekWikidataLabel {
    # The names of entities in a language, else in the one of every language, English, French
    param([object[]] $Entities, [string] $Language)
    $names = @{}
    foreach ($entity in $Entities) {
        if (-not $entity.PSObject.Properties['labels']) { continue }
        foreach ($code in @($Language, 'mul', 'en', 'fr')) {
            if ($entity.labels.PSObject.Properties[$code]) { $names[$entity.id] = $entity.labels.$code.value; break }
        }
    }
    return $names
}
