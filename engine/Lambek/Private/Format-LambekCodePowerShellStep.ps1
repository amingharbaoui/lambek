function Format-LambekCodePowerShellStep {
    param([pscustomobject] $Step)

    $quote = { param($text) ConvertTo-LambekCodeLiteral -Value $text -Language PowerShell }

    if ($Step.Operation -eq 'rename') {
        return "Invoke-TaskRename -Source $(& $quote $Step.Source) -NewName $(& $quote $Step.NewName) -Apply `$Apply"
    }
    if ($Step.Operation -eq 'create') {
        $folder = '$false'
        if ($Step.Kind -eq 'Directory') { $folder = '$true' }
        return "Invoke-TaskCreate -Path $(& $quote $Step.Path) -Folder $folder -Apply `$Apply"
    }

    # The filters that were asked, one per line
    $arguments = [System.Collections.Generic.List[string]]::new()
    $arguments.Add("Root = $(& $quote $Step.Root)")
    if ($Step.Recurse) { $arguments.Add('Recurse = $true') }
    if ($null -ne $Step.Name) { $arguments.Add("Name = $(& $quote $Step.Name)") }
    if ($null -ne $Step.Extensions) { $arguments.Add("Extensions = @($(@($Step.Extensions | ForEach-Object { & $quote $_ }) -join ', '))") }
    if ($Step.ExceptExtensions.Count -gt 0) { $arguments.Add("ExceptExtensions = @($(@($Step.ExceptExtensions | ForEach-Object { & $quote $_ }) -join ', '))") }
    if ($null -ne $Step.ExceptName) { $arguments.Add("ExceptName = $(& $quote $Step.ExceptName)") }
    if ($null -ne $Step.OlderThanSeconds) { $arguments.Add("OlderThan = $($Step.OlderThanSeconds)") }
    if ($null -ne $Step.NewerThanSeconds) { $arguments.Add("NewerThan = $($Step.NewerThanSeconds)") }
    if ($null -ne $Step.MinSize) { $arguments.Add("MinSize = $($Step.MinSize)") }
    if ($null -ne $Step.MaxSize) { $arguments.Add("MaxSize = $($Step.MaxSize)") }
    if ($null -ne $Step.Order) { $arguments.Add("Order = $(& $quote $Step.Order)") }
    if ($null -ne $Step.Count) { $arguments.Add("Count = $($Step.Count)") }
    if ($null -ne $Step.FreeBytes) { $arguments.Add("FreeBytes = $($Step.FreeBytes)") }

    $lines = [System.Collections.Generic.List[string]]::new()
    $lines.Add('$filter = @{')
    foreach ($argument in $arguments) { $lines.Add("    $argument") }
    $lines.Add('}')
    $lines.Add('$files = Select-TaskFile @filter')
    switch ($Step.Operation) {
        'list' { $lines.Add('Write-TaskList -Files $files') }
        'delete' { $lines.Add('Invoke-TaskDelete -Files $files -Apply $Apply') }
        'copy' { $lines.Add("Invoke-TaskTransfer -Files `$files -Destination $(& $quote $Step.Destination) -Move `$false -Apply `$Apply") }
        'move' { $lines.Add("Invoke-TaskTransfer -Files `$files -Destination $(& $quote $Step.Destination) -Move `$true -Apply `$Apply") }
    }
    return $lines.ToArray()
}
