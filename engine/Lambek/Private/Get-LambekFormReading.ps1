function Get-LambekFormReading {
    [CmdletBinding()]
    param(
        # The request read as typed
        [Parameter(Mandatory)]
        [pscustomobject] $Request
    )

    # The sentence a learned turn of phrase stands for, with the values of this request in its holes
    $forms = Get-LambekFormStore
    if (-not $forms.ContainsKey($Request.Language)) { return $null }
    $key = Get-LambekFormKey -Request $Request
    if (-not $forms[$Request.Language].ContainsKey($key)) { return $null }
    $form = $forms[$Request.Language][$key]
    $entities = @($Request.Entities)
    $slots = @($form['Slots'])
    if ($slots.Count -ne $entities.Count) { return $null }
    $values = foreach ($slot in $slots) {
        if ([int] $slot -lt 0 -or [int] $slot -ge $entities.Count) { return $null }
        "$($entities[[int] $slot].Raw)"
    }
    try { return "$($form['To'])" -f @($values) } catch { return $null }
}
