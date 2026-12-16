function Format-LambekCodeRustStep {
    param([pscustomobject] $Step)

    $quote = { param($text) ConvertTo-LambekCodeLiteral -Value $text -Language Rust }

    if ($Step.Operation -eq 'rename') {
        return "rename_item($(& $quote $Step.Source), $(& $quote $Step.NewName), apply)?;"
    }
    if ($Step.Operation -eq 'create') {
        $folder = 'false'
        if ($Step.Kind -eq 'Directory') { $folder = 'true' }
        return "create_item($(& $quote $Step.Path), $folder, apply)?;"
    }

    # The filters that were asked, one per line; the others keep their empty value
    $fields = [System.Collections.Generic.List[string]]::new()
    if ($Step.Recurse) { $fields.Add('recurse: true') }
    if ($null -ne $Step.Name) { $fields.Add("name: Some($(& $quote $Step.Name))") }
    if ($null -ne $Step.Extensions) { $fields.Add("extensions: Some(&[$(@($Step.Extensions | ForEach-Object { & $quote $_ }) -join ', ')])") }
    if ($Step.ExceptExtensions.Count -gt 0) { $fields.Add("except_extensions: &[$(@($Step.ExceptExtensions | ForEach-Object { & $quote $_ }) -join ', ')]") }
    if ($null -ne $Step.ExceptName) { $fields.Add("except_name: Some($(& $quote $Step.ExceptName))") }
    if ($null -ne $Step.OlderThanSeconds) { $fields.Add("older_than: Some($($Step.OlderThanSeconds))") }
    if ($null -ne $Step.NewerThanSeconds) { $fields.Add("newer_than: Some($($Step.NewerThanSeconds))") }
    if ($null -ne $Step.MinSize) { $fields.Add("min_size: Some($($Step.MinSize))") }
    if ($null -ne $Step.MaxSize) { $fields.Add("max_size: Some($($Step.MaxSize))") }
    if ($null -ne $Step.Order) { $fields.Add("order: Some($(& $quote $Step.Order))") }
    if ($null -ne $Step.Count) { $fields.Add("count: Some($($Step.Count))") }
    if ($null -ne $Step.FreeBytes) { $fields.Add("free_bytes: Some($($Step.FreeBytes))") }

    $lines = [System.Collections.Generic.List[string]]::new()
    $lines.Add('let filter = Filter {')
    foreach ($field in $fields) { $lines.Add("    $field,") }
    $lines.Add('    ..Default::default()')
    $lines.Add('};')
    $lines.Add("let files = select_files($(& $quote $Step.Root), &filter)?;")
    switch ($Step.Operation) {
        'list' { $lines.Add('list_files(&files);') }
        'delete' { $lines.Add('delete_files(&files, apply)?;') }
        'copy' { $lines.Add("transfer_files(&files, $(& $quote $Step.Destination), false, apply)?;") }
        'move' { $lines.Add("transfer_files(&files, $(& $quote $Step.Destination), true, apply)?;") }
    }
    return $lines.ToArray()
}
