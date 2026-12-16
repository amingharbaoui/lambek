function Format-LambekCodeJavaScriptStep {
    param([pscustomobject] $Step)

    $quote = { param($text) ConvertTo-LambekCodeLiteral -Value $text -Language JavaScript }

    if ($Step.Operation -eq 'rename') {
        return "renameItem($(& $quote $Step.Source), $(& $quote $Step.NewName), apply);"
    }
    if ($Step.Operation -eq 'create') {
        $folder = 'false'
        if ($Step.Kind -eq 'Directory') { $folder = 'true' }
        return "createItem($(& $quote $Step.Path), $folder, apply);"
    }

    # The filters that were asked, one per line
    $options = [System.Collections.Generic.List[string]]::new()
    if ($Step.Recurse) { $options.Add('recurse: true') }
    if ($null -ne $Step.Name) { $options.Add("name: $(& $quote $Step.Name)") }
    if ($null -ne $Step.Extensions) { $options.Add("extensions: [$(@($Step.Extensions | ForEach-Object { & $quote $_ }) -join ', ')]") }
    if ($Step.ExceptExtensions.Count -gt 0) { $options.Add("exceptExtensions: [$(@($Step.ExceptExtensions | ForEach-Object { & $quote $_ }) -join ', ')]") }
    if ($null -ne $Step.ExceptName) { $options.Add("exceptName: $(& $quote $Step.ExceptName)") }
    if ($null -ne $Step.OlderThanSeconds) { $options.Add("olderThan: $($Step.OlderThanSeconds)") }
    if ($null -ne $Step.NewerThanSeconds) { $options.Add("newerThan: $($Step.NewerThanSeconds)") }
    if ($null -ne $Step.MinSize) { $options.Add("minSize: $($Step.MinSize)") }
    if ($null -ne $Step.MaxSize) { $options.Add("maxSize: $($Step.MaxSize)") }
    if ($null -ne $Step.Order) { $options.Add("order: $(& $quote $Step.Order)") }
    if ($null -ne $Step.Count) { $options.Add("count: $($Step.Count)") }
    if ($null -ne $Step.FreeBytes) { $options.Add("freeBytes: $($Step.FreeBytes)") }

    $lines = [System.Collections.Generic.List[string]]::new()
    if ($options.Count -eq 0) {
        $lines.Add("files = selectFiles($(& $quote $Step.Root), {});")
    }
    else {
        $lines.Add("files = selectFiles($(& $quote $Step.Root), {")
        foreach ($option in $options) { $lines.Add("  $option,") }
        $lines.Add('});')
    }
    switch ($Step.Operation) {
        'list' { $lines.Add('listFiles(files);') }
        'delete' { $lines.Add('deleteFiles(files, apply);') }
        'copy' { $lines.Add("transferFiles(files, $(& $quote $Step.Destination), false, apply);") }
        'move' { $lines.Add("transferFiles(files, $(& $quote $Step.Destination), true, apply);") }
    }
    return $lines.ToArray()
}
