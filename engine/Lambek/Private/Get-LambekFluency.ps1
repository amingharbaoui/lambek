function Get-LambekFluency {
    param([string] $Language)

    # How the language sounds (Data/Speech), read once
    if ($null -eq $script:Fluency) { $script:Fluency = @{} }
    if (-not $script:Fluency.ContainsKey($Language)) {
        $path = Join-Path $PSScriptRoot "../Data/Speech/$Language.fluency.gz"
        $model = $null
        if (Test-Path -LiteralPath $path -PathType Leaf) { $model = [LambekLoading]::Fluency([IO.Path]::GetFullPath($path)) }
        $script:Fluency[$Language] = $model
    }
    return $script:Fluency[$Language]
}
