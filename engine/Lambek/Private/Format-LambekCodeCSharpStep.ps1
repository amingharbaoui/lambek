function Format-LambekCodeCSharpStep {
    param([pscustomobject] $Step)

    $quote = { param($text) ConvertTo-LambekCodeLiteral -Value $text -Language CSharp }

    if ($Step.Operation -eq 'rename') {
        return "RenameItem($(& $quote $Step.Source), $(& $quote $Step.NewName), apply);"
    }
    if ($Step.Operation -eq 'create') {
        $folder = 'false'
        if ($Step.Kind -eq 'Directory') { $folder = 'true' }
        return "CreateItem($(& $quote $Step.Path), $folder, apply);"
    }

    # The filters that were asked, one per line
    $lines = [System.Collections.Generic.List[string]]::new()
    $lines.Add('filter = new Filter();')
    if ($Step.Recurse) { $lines.Add('filter.Recurse = true;') }
    if ($null -ne $Step.Name) { $lines.Add("filter.Name = $(& $quote $Step.Name);") }
    if ($null -ne $Step.Extensions) { $lines.Add("filter.Extensions = new string[] { $(@($Step.Extensions | ForEach-Object { & $quote $_ }) -join ', ') };") }
    if ($Step.ExceptExtensions.Count -gt 0) { $lines.Add("filter.ExceptExtensions = new string[] { $(@($Step.ExceptExtensions | ForEach-Object { & $quote $_ }) -join ', ') };") }
    if ($null -ne $Step.ExceptName) { $lines.Add("filter.ExceptName = $(& $quote $Step.ExceptName);") }
    if ($null -ne $Step.OlderThanSeconds) { $lines.Add("filter.OlderThan = $($Step.OlderThanSeconds)L;") }
    if ($null -ne $Step.NewerThanSeconds) { $lines.Add("filter.NewerThan = $($Step.NewerThanSeconds)L;") }
    if ($null -ne $Step.MinSize) { $lines.Add("filter.MinSize = $($Step.MinSize)L;") }
    if ($null -ne $Step.MaxSize) { $lines.Add("filter.MaxSize = $($Step.MaxSize)L;") }
    if ($null -ne $Step.Order) { $lines.Add("filter.Order = $(& $quote $Step.Order);") }
    if ($null -ne $Step.Count) { $lines.Add("filter.Count = $($Step.Count);") }
    if ($null -ne $Step.FreeBytes) { $lines.Add("filter.FreeBytes = $($Step.FreeBytes)L;") }
    $lines.Add("files = SelectFiles($(& $quote $Step.Root), filter);")
    switch ($Step.Operation) {
        'list' { $lines.Add('ListFiles(files);') }
        'delete' { $lines.Add('DeleteFiles(files, apply);') }
        'copy' { $lines.Add("TransferFiles(files, $(& $quote $Step.Destination), false, apply);") }
        'move' { $lines.Add("TransferFiles(files, $(& $quote $Step.Destination), true, apply);") }
    }
    return $lines.ToArray()
}
