#Requires -Version 7.2
# What Lambek may do with code it is given: say what is wrong with it, say what is in it, and run its tests. It asks
# the tool made for the language (the PowerShell parser and PSScriptAnalyzer, Pester, the Python, Node.js and Bash
# parsers, pytest) and says what the tool says, with the line. A tool that is not on this machine is said, never
# guessed: a file is "OK" only when a tool read it and found nothing. Reading and outlining write nothing and run
# nothing; running tests runs the code of the tests, so it is asked for first and can be simulated.

Set-StrictMode -Version Latest

# The analyzer of PowerShell, when this machine has it (loaded here, so the scripts of a plan cannot call it). The
# test runner, Pester, is loaded only to run tests (Import-LambekCodePester): where it cannot start, as in a sandbox that
# hides the programs it looks for, the other actions of the pack still work
if (Get-Module -ListAvailable -Name PSScriptAnalyzer) {
    try { Import-Module -Name PSScriptAnalyzer -ErrorAction Stop }
    catch { Write-Verbose "PSScriptAnalyzer could not be loaded: $($_.Exception.Message)" }
}

# The most files read when a folder is given
$script:MostFiles = 200
# The programs found that really run, by name, once per session (Get-LambekCodeProgram)
$script:Programs = @{}

# The kind of code of a file, from its extension
$script:Kinds = @{
    '.ps1' = 'powershell'; '.psm1' = 'powershell'; '.psd1' = 'powershell'
    '.json' = 'json'
    '.py' = 'python'
    '.sh' = 'bash'; '.bash' = 'bash'
    '.js' = 'javascript'; '.mjs' = 'javascript'; '.cjs' = 'javascript'
}

function Get-LambekCodeRow {
    param([string] $File, $Line, [string] $Severity, [string] $Rule, [string] $Message)
    [pscustomobject]@{ File = $File; Line = $Line; Severity = $Severity; Rule = $Rule; Message = $Message }
}

function Import-LambekCodePester {
    # Pester 5 or later, loaded the first time tests run; whether it is there and starts
    if (Get-Command -Name Invoke-Pester -ErrorAction SilentlyContinue) { return $true }
    if (-not (Get-Module -ListAvailable -Name Pester | Where-Object { $_.Version.Major -ge 5 })) { return $false }
    try { Import-Module -Name Pester -MinimumVersion 5.0 -ErrorAction Stop }
    catch {
        Write-Verbose "Pester could not be loaded: $($_.Exception.Message)"
        return $false
    }
    return [bool] (Get-Command -Name Invoke-Pester -ErrorAction SilentlyContinue)
}

function Get-LambekCodeProgram {
    # The program of this name on this machine that really runs, or nothing. A name is not enough: on Windows without
    # Python, "python" is a shortcut to the Store that runs nothing, and its errors are no error of the file read
    param([string[]] $Name)
    foreach ($one in $Name) {
        if ($script:Programs.ContainsKey($one)) {
            if ($script:Programs[$one]) { return $script:Programs[$one] }
            continue
        }
        $script:Programs[$one] = $null
        foreach ($found in @(Get-Command -Name $one -CommandType Application -ErrorAction SilentlyContinue)) {
            try {
                $null = & $found.Source --version 2>&1
                if ($LASTEXITCODE -eq 0) { $script:Programs[$one] = $found.Source; break }
            }
            catch { Write-Verbose "$($found.Source) does not run: $($_.Exception.Message)" }
        }
        if ($script:Programs[$one]) { return $script:Programs[$one] }
    }
}

function Read-LambekCodeProgram {
    # What a program says on its error output when it is given a file, and whether it was content
    param([string] $Program, [string[]] $Arguments)
    $lines = @(& $Program @Arguments 2>&1 | ForEach-Object { "$_".TrimEnd() } | Where-Object { $_ })
    [pscustomobject]@{ Ok = ($LASTEXITCODE -eq 0); Lines = $lines }
}

function Test-LambekCodeFile {
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param([Parameter(Mandatory)] [string] $File)

    $kind = $script:Kinds[[IO.Path]::GetExtension($File).ToLowerInvariant()]
    $rows = [System.Collections.Generic.List[object]]::new()
    switch ($kind) {
        'powershell' {
            $tokens = $null
            $errors = $null
            $null = [System.Management.Automation.Language.Parser]::ParseFile($File, [ref] $tokens, [ref] $errors)
            foreach ($problem in $errors) { $rows.Add((Get-LambekCodeRow $File $problem.Extent.StartLineNumber 'Error' $problem.ErrorId $problem.Message)) }
            # The analyzer reads the file; with a syntax error it has nothing more to add
            if ($errors.Count -eq 0) {
                if (Get-Command -Name Invoke-ScriptAnalyzer -ErrorAction SilentlyContinue) {
                    foreach ($finding in @(Invoke-ScriptAnalyzer -Path $File -ErrorAction SilentlyContinue)) {
                        $rows.Add((Get-LambekCodeRow $File $finding.Line "$($finding.Severity)" $finding.RuleName $finding.Message))
                    }
                }
                else { $rows.Add((Get-LambekCodeRow $File '' 'Skipped' 'PSScriptAnalyzer' 'PSScriptAnalyzer is not installed here: only the syntax was read.')) }
            }
        }
        'json' {
            # The strict reader of .NET: ConvertFrom-Json lets a comma before a closing bracket through
            try {
                $text = Get-Content -LiteralPath $File -Raw -ErrorAction Stop
                if ([string]::IsNullOrWhiteSpace($text)) { throw 'The file is empty.' }
                $document = [System.Text.Json.JsonDocument]::Parse($text)
                $document.Dispose()
            }
            catch {
                $line = ''
                $cause = $_.Exception
                while ($cause.InnerException) { $cause = $cause.InnerException }
                if ($cause -is [System.Text.Json.JsonException] -and $null -ne $cause.LineNumber) { $line = [int] $cause.LineNumber + 1 }
                $rows.Add((Get-LambekCodeRow $File $line 'Error' 'json' ($cause.Message -replace '\s+', ' ')))
            }
        }
        'python' {
            $program = Get-LambekCodeProgram @('python3', 'python')
            if (-not $program) { $rows.Add((Get-LambekCodeRow $File '' 'Skipped' 'python' 'Python is not installed here: this file was not read.')) }
            else {
                # ast.parse reads the file and writes nothing (py_compile would write a cache)
                $said = Read-LambekCodeProgram $program @('-c', 'import ast,sys; ast.parse(open(sys.argv[1], encoding="utf-8").read(), sys.argv[1])', $File)
                if (-not $said.Ok) {
                    $line = ''
                    $found = $said.Lines | Select-String -Pattern 'line (\d+)' | Select-Object -First 1
                    if ($found) { $line = [int] $found.Matches[0].Groups[1].Value }
                    $rows.Add((Get-LambekCodeRow $File $line 'Error' 'python' ($said.Lines | Select-Object -Last 1)))
                }
            }
        }
        'bash' {
            $program = Get-LambekCodeProgram @('bash')
            if (-not $program) { $rows.Add((Get-LambekCodeRow $File '' 'Skipped' 'bash' 'Bash is not installed here: this file was not read.')) }
            else {
                $said = Read-LambekCodeProgram $program @('-n', $File)
                if (-not $said.Ok) {
                    $line = ''
                    $found = $said.Lines | Select-String -Pattern ':\s*line (\d+)' | Select-Object -First 1
                    if ($found) { $line = [int] $found.Matches[0].Groups[1].Value }
                    $rows.Add((Get-LambekCodeRow $File $line 'Error' 'bash' ($said.Lines | Select-Object -First 1)))
                }
            }
        }
        'javascript' {
            $program = Get-LambekCodeProgram @('node', 'nodejs')
            if (-not $program) { $rows.Add((Get-LambekCodeRow $File '' 'Skipped' 'node' 'Node.js is not installed here: this file was not read.')) }
            else {
                $said = Read-LambekCodeProgram $program @('--check', $File)
                if (-not $said.Ok) {
                    $line = ''
                    $found = $said.Lines | Select-String -Pattern ':(\d+)\s*$' | Select-Object -First 1
                    if ($found) { $line = [int] $found.Matches[0].Groups[1].Value }
                    $message = $said.Lines | Where-Object { $_ -match 'Error' } | Select-Object -First 1
                    if (-not $message) { $message = $said.Lines | Select-Object -First 1 }
                    $rows.Add((Get-LambekCodeRow $File $line 'Error' 'node' $message))
                }
            }
        }
        default {
            $rows.Add((Get-LambekCodeRow $File '' 'Skipped' '' "No checker for $([IO.Path]::GetExtension($File)) files: not read."))
        }
    }
    if ($rows.Count -eq 0) { $rows.Add((Get-LambekCodeRow $File '' 'OK' $kind "No problem found by the $kind reader.")) }
    $rows
}

function Test-LambekCode {
    <#
    .SYNOPSIS
        Reads a code file, or the code files of a folder, with the tool of their language and says what is wrong.
    .EXAMPLE
        Test-LambekCode -Path .\Get-Report.ps1
    #>
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param([Parameter(Mandatory)] [string] $Path)

    if (-not (Test-Path -LiteralPath $Path)) { throw "There is no file or folder $Path." }
    $item = Get-Item -LiteralPath $Path
    if ($item.PSIsContainer) {
        # The files of the languages Lambek reads, without the folders other tools keep
        $files = @(Get-ChildItem -LiteralPath $item.FullName -File -Recurse -ErrorAction SilentlyContinue |
                Where-Object { $script:Kinds.ContainsKey($_.Extension.ToLowerInvariant()) -and $_.FullName -notmatch '[\\/](\.git|node_modules)[\\/]' } |
                Sort-Object -Property FullName)
        if ($files.Count -eq 0) { throw "There is no code Lambek can read in $Path." }
        if ($files.Count -gt $script:MostFiles) { throw "There are $($files.Count) code files in ${Path}: Lambek reads at most $($script:MostFiles) at a time. Give a smaller folder." }
    }
    else { $files = @($item) }
    foreach ($file in $files) { Test-LambekCodeFile -File $file.FullName }
}

function Get-LambekCodeFile {
    # The code files of a file or a folder, in a fixed order, of the kinds asked for
    param([Parameter(Mandatory)] [string] $Path, [string[]] $Kind)
    if (-not (Test-Path -LiteralPath $Path)) { throw "There is no file or folder $Path." }
    $item = Get-Item -LiteralPath $Path
    if (-not $item.PSIsContainer) { return @($item) }
    $files = @(Get-ChildItem -LiteralPath $item.FullName -File -Recurse -ErrorAction SilentlyContinue |
            Where-Object { $script:Kinds[$_.Extension.ToLowerInvariant()] -in $Kind -and $_.FullName -notmatch '[\\/](\.git|node_modules|\.venv|__pycache__)[\\/]' } |
            Sort-Object -Property FullName)
    if ($files.Count -eq 0) { throw "There is no code Lambek can read in $Path." }
    if ($files.Count -gt $script:MostFiles) { throw "There are $($files.Count) code files in ${Path}: Lambek reads at most $($script:MostFiles) at a time. Give a smaller folder." }
    $files
}

function Get-LambekOutlineRow {
    param([string] $File, $Line, [string] $Kind, [string] $Name, [string] $Parameters)
    [pscustomobject]@{ File = $File; Line = $Line; Kind = $Kind; Name = $Name; Parameters = $Parameters }
}

function Get-LambekCodeOutlineFile {
    # What one file declares: its functions, classes, methods and parameters, read by the parser of its language
    param([Parameter(Mandatory)] [string] $File)
    $kind = $script:Kinds[[IO.Path]::GetExtension($File).ToLowerInvariant()]
    $rows = [System.Collections.Generic.List[object]]::new()
    switch ($kind) {
        'powershell' {
            $tokens = $null
            $errors = $null
            $ast = [System.Management.Automation.Language.Parser]::ParseFile($File, [ref] $tokens, [ref] $errors)
            if ($errors.Count -gt 0) {
                $rows.Add((Get-LambekOutlineRow $File $errors[0].Extent.StartLineNumber 'Error' $errors[0].ErrorId $errors[0].Message))
                break
            }
            if ($ast.ParamBlock) {
                $rows.Add((Get-LambekOutlineRow $File $ast.ParamBlock.Extent.StartLineNumber 'script' ([IO.Path]::GetFileName($File)) (@($ast.ParamBlock.Parameters.Name.VariablePath.UserPath) -join ', ')))
            }
            foreach ($found in $ast.FindAll({ param($node)
                        $node -is [System.Management.Automation.Language.FunctionDefinitionAst] -or
                        $node -is [System.Management.Automation.Language.TypeDefinitionAst] }, $true)) {
                if ($found -is [System.Management.Automation.Language.TypeDefinitionAst]) {
                    $what = $(if ($found.IsEnum) { 'enum' } else { 'class' })
                    $rows.Add((Get-LambekOutlineRow $File $found.Extent.StartLineNumber $what $found.Name ''))
                    foreach ($member in $found.Members) {
                        if ($member -is [System.Management.Automation.Language.FunctionMemberAst]) {
                            $rows.Add((Get-LambekOutlineRow $File $member.Extent.StartLineNumber 'method' "$($found.Name).$($member.Name)" (@($member.Parameters.Name.VariablePath.UserPath) -join ', ')))
                        }
                    }
                    continue
                }
                $parameters = @($found.Parameters)
                if ($found.Body.ParamBlock) { $parameters = @($found.Body.ParamBlock.Parameters) }
                $rows.Add((Get-LambekOutlineRow $File $found.Extent.StartLineNumber 'function' $found.Name (@($parameters | ForEach-Object { $_.Name.VariablePath.UserPath }) -join ', ')))
            }
        }
        'python' {
            $program = Get-LambekCodeProgram @('python3', 'python')
            if (-not $program) { $rows.Add((Get-LambekOutlineRow $File '' 'Skipped' 'python' 'Python is not installed here: this file was not read.')); break }
            # ast reads the file and writes nothing; one line of JSON per thing declared, in the order of the file
            $reader = @'
import ast, json, sys
tree = ast.parse(open(sys.argv[1], encoding="utf-8").read(), sys.argv[1])
def visit(node, owner, in_class):
    for child in ast.iter_child_nodes(node):
        if isinstance(child, (ast.FunctionDef, ast.AsyncFunctionDef)):
            a = child.args
            names = [x.arg for x in a.posonlyargs + a.args + a.kwonlyargs]
            if a.vararg: names.append("*" + a.vararg.arg)
            if a.kwarg: names.append("**" + a.kwarg.arg)
            print(json.dumps({"Line": child.lineno, "Kind": "method" if in_class else "function", "Name": owner + child.name, "Parameters": ", ".join(names)}))
            visit(child, owner + child.name + ".", False)
        elif isinstance(child, ast.ClassDef):
            print(json.dumps({"Line": child.lineno, "Kind": "class", "Name": owner + child.name, "Parameters": ""}))
            visit(child, owner + child.name + ".", True)
        else:
            visit(child, owner, in_class)
visit(tree, "", False)
'@
            $said = Read-LambekCodeProgram $program @('-c', $reader, $File)
            if (-not $said.Ok) {
                $line = ''
                $found = $said.Lines | Select-String -Pattern 'line (\d+)' | Select-Object -First 1
                if ($found) { $line = [int] $found.Matches[0].Groups[1].Value }
                $rows.Add((Get-LambekOutlineRow $File $line 'Error' 'python' ($said.Lines | Select-Object -Last 1)))
                break
            }
            foreach ($text in $said.Lines) {
                $one = $text | ConvertFrom-Json
                $rows.Add((Get-LambekOutlineRow $File $one.Line $one.Kind $one.Name $one.Parameters))
            }
        }
        default {
            $rows.Add((Get-LambekOutlineRow $File '' 'Skipped' '' "Lambek reads the outline of PowerShell and Python files only: $([IO.Path]::GetExtension($File)) not read."))
        }
    }
    if ($rows.Count -eq 0) { $rows.Add((Get-LambekOutlineRow $File '' 'Nothing' '' 'No function or class is declared in this file.')) }
    $rows | Sort-Object -Property @{ Expression = { if ($_.Line -is [int]) { $_.Line } else { 0 } } }, Name
}

function Get-LambekCodeOutline {
    <#
    .SYNOPSIS
        Says what a code file, or the code files of a folder, declare: functions, classes, methods and parameters.
    .EXAMPLE
        Get-LambekCodeOutline -Path .\Get-Report.ps1
    #>
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param([Parameter(Mandatory)] [string] $Path)

    foreach ($file in @(Get-LambekCodeFile -Path $Path -Kind 'powershell', 'python')) {
        Get-LambekCodeOutlineFile -File $file.FullName
    }
}

function Get-LambekTestRow {
    # One test and its result; a test file that would run is named by its file
    param([string] $Framework, [string] $File, [string] $Test, [string] $Result, [string] $Message)
    $name = $(if ($Test) { $Test } else { [IO.Path]::GetFileName($File) })
    [pscustomobject]@{ Framework = $Framework; Name = $name; Result = $Result; Message = $Message; File = $File }
}

function Get-LambekTestFile {
    # The test files under a path: Pester files (*.Tests.ps1) and pytest files (test_*.py, *_test.py)
    param([Parameter(Mandatory)] [string] $Path)
    if (-not (Test-Path -LiteralPath $Path)) { throw "There is no file or folder $Path." }
    $item = Get-Item -LiteralPath $Path
    $files = @($item)
    if ($item.PSIsContainer) {
        $files = @(Get-ChildItem -LiteralPath $item.FullName -File -Recurse -ErrorAction SilentlyContinue |
                Where-Object { $_.FullName -notmatch '[\\/](\.git|node_modules|\.venv|__pycache__)[\\/]' })
    }
    [pscustomobject]@{
        Pester = @($files | Where-Object { $_.Name -like '*.Tests.ps1' } | Sort-Object -Property FullName)
        Pytest = @($files | Where-Object { $_.Name -like 'test_*.py' -or $_.Name -like '*_test.py' } | Sort-Object -Property FullName)
    }
}

function Invoke-LambekCodeTest {
    <#
    .SYNOPSIS
        Runs the tests of a file or a folder (Pester for PowerShell, pytest for Python) and says what passed and failed.
    .DESCRIPTION
        Running tests runs their code. With -WhatIf, only the test files that would run are said.
    .EXAMPLE
        Invoke-LambekCodeTest -Path .\tests -WhatIf
    #>
    [CmdletBinding(SupportsShouldProcess)]
    [OutputType([pscustomobject])]
    param([Parameter(Mandatory)] [string] $Path)

    $found = Get-LambekTestFile -Path $Path
    if ($found.Pester.Count + $found.Pytest.Count -eq 0) { throw "There are no tests Lambek can run in $Path (Pester *.Tests.ps1, pytest test_*.py)." }

    if ($found.Pester.Count -gt 0) {
        if (-not $PSCmdlet.ShouldProcess($Path, "Run $($found.Pester.Count) Pester test file(s)")) {
            foreach ($file in $found.Pester) { Get-LambekTestRow 'Pester' $file.FullName '' 'WouldRun' '' }
        }
        elseif (-not (Import-LambekCodePester)) {
            Get-LambekTestRow 'Pester' $Path '' 'Skipped' 'Pester 5 is not installed here, or cannot start: the PowerShell tests were not run.'
        }
        else {
            $configuration = New-PesterConfiguration
            $configuration.Run.Path = @($found.Pester.FullName)
            $configuration.Run.PassThru = $true
            $configuration.Output.Verbosity = 'None'
            $result = Invoke-Pester -Configuration $configuration
            foreach ($test in @($result.Tests | Sort-Object -Property { $_.ScriptBlock.File }, ExpandedPath)) {
                $message = ''
                if ($test.Result -eq 'Failed' -and $test.ErrorRecord) { $message = ("$($test.ErrorRecord[0].Exception.Message)" -replace '\s+', ' ').Trim() }
                Get-LambekTestRow 'Pester' $test.ScriptBlock.File $test.ExpandedPath "$($test.Result)" $message
            }
        }
    }

    if ($found.Pytest.Count -gt 0) {
        $program = Get-LambekCodeProgram @('python3', 'python')
        if (-not $PSCmdlet.ShouldProcess($Path, "Run $($found.Pytest.Count) pytest file(s)")) {
            foreach ($file in $found.Pytest) { Get-LambekTestRow 'pytest' $file.FullName '' 'WouldRun' '' }
        }
        elseif (-not $program -or -not (Read-LambekCodeProgram $program @('-m', 'pytest', '--version')).Ok) {
            Get-LambekTestRow 'pytest' $Path '' 'Skipped' 'pytest is not installed here: the Python tests were not run.'
        }
        else {
            # -rA lists every test with its result; no cache is written next to the tests
            $said = Read-LambekCodeProgram $program (@('-m', 'pytest', '-q', '-rA', '--no-header', '-p', 'no:cacheprovider') + @($found.Pytest.FullName))
            foreach ($text in $said.Lines) {
                if ($text -match '^(PASSED|FAILED|SKIPPED|ERROR|XFAIL|XPASS)\s+(\S+?)(?:\s+-\s+(.*))?$') {
                    $test = $Matches[2]
                    $file = ($test -split '::')[0]
                    Get-LambekTestRow 'pytest' $file $test ((Get-Culture).TextInfo.ToTitleCase($Matches[1].ToLowerInvariant())) "$($Matches[3])"
                }
            }
        }
    }
}

Export-ModuleMember -Function Test-LambekCode, Get-LambekCodeOutline, Invoke-LambekCodeTest
