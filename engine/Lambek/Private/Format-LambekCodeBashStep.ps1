function Format-LambekCodeBashStep {
    param([pscustomobject] $Step)

    $quote = { param($text) ConvertTo-LambekCodeLiteral -Value $text -Language Bash }

    if ($Step.Operation -eq 'rename') {
        return "rename_item $(& $quote $Step.Source) $(& $quote $Step.NewName)"
    }
    if ($Step.Operation -eq 'create') {
        $kind = 'file'
        if ($Step.Kind -eq 'Directory') { $kind = 'folder' }
        return "create_item $(& $quote $Step.Path) $kind"
    }

    # The filters that were asked, one per line
    $lines = [System.Collections.Generic.List[string]]::new()
    $lines.Add('reset_filter')
    if ($Step.Recurse) { $lines.Add('RECURSE=1') }
    if ($null -ne $Step.Name) { $lines.Add('NAME_SET=1'); $lines.Add("NAME=$(& $quote $Step.Name)") }
    if ($null -ne $Step.Extensions) {
        $lines.Add('EXTENSIONS_SET=1')
        $lines.Add("EXTENSIONS=($(@($Step.Extensions | ForEach-Object { & $quote $_ }) -join ' '))")
    }
    if ($Step.ExceptExtensions.Count -gt 0) { $lines.Add("EXCEPT_EXTENSIONS=($(@($Step.ExceptExtensions | ForEach-Object { & $quote $_ }) -join ' '))") }
    if ($null -ne $Step.ExceptName) { $lines.Add('EXCEPT_NAME_SET=1'); $lines.Add("EXCEPT_NAME=$(& $quote $Step.ExceptName)") }
    if ($null -ne $Step.OlderThanSeconds) { $lines.Add("OLDER_THAN=$($Step.OlderThanSeconds)") }
    if ($null -ne $Step.NewerThanSeconds) { $lines.Add("NEWER_THAN=$($Step.NewerThanSeconds)") }
    if ($null -ne $Step.MinSize) { $lines.Add("MIN_SIZE=$($Step.MinSize)") }
    if ($null -ne $Step.MaxSize) { $lines.Add("MAX_SIZE=$($Step.MaxSize)") }
    if ($null -ne $Step.Order) { $lines.Add("ORDER=$(& $quote $Step.Order)") }
    if ($null -ne $Step.Count) { $lines.Add("COUNT=$($Step.Count)") }
    if ($null -ne $Step.FreeBytes) { $lines.Add("FREE_BYTES=$($Step.FreeBytes)") }
    $lines.Add("select_files $(& $quote $Step.Root)")
    switch ($Step.Operation) {
        'list' { $lines.Add('list_files') }
        'delete' { $lines.Add('delete_files') }
        'copy' { $lines.Add("transfer_files $(& $quote $Step.Destination) copy") }
        'move' { $lines.Add("transfer_files $(& $quote $Step.Destination) move") }
    }
    return $lines.ToArray()
}
