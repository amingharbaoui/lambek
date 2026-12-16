function Format-LambekCodePythonStep {
    param([pscustomobject] $Step)

    $quote = { param($text) ConvertTo-LambekCodeLiteral -Value $text -Language Python }

    if ($Step.Operation -eq 'rename') {
        return "rename_item($(& $quote $Step.Source), $(& $quote $Step.NewName), apply)"
    }
    if ($Step.Operation -eq 'create') {
        $folder = 'False'
        if ($Step.Kind -eq 'Directory') { $folder = 'True' }
        return "create_item($(& $quote $Step.Path), $folder, apply)"
    }

    # The filters that were asked, one per line
    $arguments = [System.Collections.Generic.List[string]]::new()
    $arguments.Add((& $quote $Step.Root))
    if ($Step.Recurse) { $arguments.Add('recurse=True') }
    if ($null -ne $Step.Name) { $arguments.Add("name=$(& $quote $Step.Name)") }
    if ($null -ne $Step.Extensions) { $arguments.Add("extensions=[$(@($Step.Extensions | ForEach-Object { & $quote $_ }) -join ', ')]") }
    if ($Step.ExceptExtensions.Count -gt 0) { $arguments.Add("except_extensions=[$(@($Step.ExceptExtensions | ForEach-Object { & $quote $_ }) -join ', ')]") }
    if ($null -ne $Step.ExceptName) { $arguments.Add("except_name=$(& $quote $Step.ExceptName)") }
    if ($null -ne $Step.OlderThanSeconds) { $arguments.Add("older_than=$($Step.OlderThanSeconds)") }
    if ($null -ne $Step.NewerThanSeconds) { $arguments.Add("newer_than=$($Step.NewerThanSeconds)") }
    if ($null -ne $Step.MinSize) { $arguments.Add("min_size=$($Step.MinSize)") }
    if ($null -ne $Step.MaxSize) { $arguments.Add("max_size=$($Step.MaxSize)") }
    if ($null -ne $Step.Order) { $arguments.Add("order=$(& $quote $Step.Order)") }
    if ($null -ne $Step.Count) { $arguments.Add("count=$($Step.Count)") }
    if ($null -ne $Step.FreeBytes) { $arguments.Add("free_bytes=$($Step.FreeBytes)") }

    $lines = [System.Collections.Generic.List[string]]::new()
    $lines.Add('files = select_files(')
    foreach ($argument in $arguments) { $lines.Add("    $argument,") }
    $lines.Add(')')
    switch ($Step.Operation) {
        'list' { $lines.Add('list_files(files)') }
        'delete' { $lines.Add('delete_files(files, apply)') }
        'copy' { $lines.Add("transfer_files(files, $(& $quote $Step.Destination), False, apply)") }
        'move' { $lines.Add("transfer_files(files, $(& $quote $Step.Destination), True, apply)") }
    }
    return $lines.ToArray()
}
