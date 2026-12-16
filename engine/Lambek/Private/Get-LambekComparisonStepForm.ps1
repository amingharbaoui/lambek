function Get-LambekComparisonStepForm {
    param([pscustomobject] $Step)

    # The shape the checker reads of one step of a way: as it was told, also when it was told with the contrary word
    if ($Step.PSObject.Properties['Turned']) { return Get-LambekComparisonForm -Item $Step.Turned }
    return Get-LambekComparisonForm -Item $Step.Item
}
