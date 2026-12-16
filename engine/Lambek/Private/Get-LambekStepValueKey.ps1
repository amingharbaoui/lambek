function Get-LambekStepValueKey {
    param([System.Collections.IDictionary] $Parameters)

    # The values in canonical form, sorted by name
    return (@($Parameters.Keys | Sort-Object -CaseSensitive | ForEach-Object { "$_=$(Format-LambekValue -Value $Parameters[$_])" }) -join ';')
}
