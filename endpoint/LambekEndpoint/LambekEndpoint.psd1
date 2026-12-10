@{
    RootModule        = 'LambekEndpoint.psm1'
    ModuleVersion     = '0.1.0'
    GUID              = 'c8b0e0a4-5f2d-4c51-9a77-2f1d3b7e6a10'
    Author            = 'Amin'
    Description       = 'The endpoint of Lambek on a server: checks again and runs the steps of a Lambek plan, nothing else.'
    PowerShellVersion = '7.2'
    FunctionsToExport = @('Invoke-LambekEndpoint')
    CmdletsToExport   = @()
    VariablesToExport = @()
    AliasesToExport   = @()
}
