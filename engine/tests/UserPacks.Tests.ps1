BeforeAll {
    Import-Module "$PSScriptRoot/../Lambek/Lambek.psd1" -Force
    Import-LambekPack -Path "$PSScriptRoot/../../dsl/files" | Out-Null

    function Send-UserPackRequest {
        param([hashtable] $Request, [string] $Audit = (Join-Path $TestDrive 'audit.jsonl'))

        $line = $Request | ConvertTo-Json -Depth 8 -Compress
        InModuleScope Lambek -Parameters @{ Line = $line; Audit = $Audit } {
            param($Line, $Audit)
            Invoke-LambekHostRequest -Line $Line -AuditPath $Audit | ConvertFrom-Json
        }
    }

    # What the page of the packs shows
    function Get-UserPackPage {
        (Send-UserPackRequest @{ id = 1; method = 'userPacks' }).result
    }

    # The action a request is read as, or nothing
    function Get-UserPackAction {
        param([string] $Text)
        @((Send-UserPackRequest @{ id = 2; method = 'ask'; params = @{ text = $Text } }).result.steps | ForEach-Object { $_.action })[0..0] -join ''
    }

    # A pack written by the user: the example the page gives, with what is changed in it, in its own folder
    function Set-UserPack {
        param([string] $Folder, [scriptblock] $Change = { })

        $pack = $example | ConvertFrom-Json -AsHashtable
        $pack.Name = $Folder
        $pack.Actions[0].Id = "$Folder.show"
        & $Change $pack
        $null = New-Item -Path (Join-Path $packs $Folder) -ItemType Directory -Force
        $pack | ConvertTo-Json -Depth 10 | Set-Content -LiteralPath (Join-Path $packs "$Folder/pack.json")
    }

    $example = (Get-UserPackPage).example.text
}

Describe 'The packs the user wrote' {

    BeforeEach {
        $packs = Join-Path $TestDrive ([guid]::NewGuid().ToString())
        InModuleScope Lambek -Parameters @{ Packs = $packs } { param($Packs) $script:UserPacks.Path = $Packs }
    }

    AfterEach {
        Remove-Item -LiteralPath $packs -Recurse -Force -ErrorAction SilentlyContinue
        InModuleScope Lambek { Import-LambekUserPack }
        InModuleScope Lambek { @($script:Packs.Values.Path) } | Should -BeLike '*dsl*files*pack.json'
    }

    It 'finds none, and writes nothing, when there is no folder' {
        (Get-UserPackPage).packs | Should -BeNullOrEmpty
        $packs | Should -Not -Exist
    }

    It 'gives an example to copy that works as it is, another one each time, never two that answer the same' {
        $asked = foreach ($number in 1..4) {
            $page = Get-UserPackPage
            $file = Join-Path $packs "$($page.example.name)/pack.json"
            $null = New-Item -Path $file -Force
            (Get-UserPackPage).packs.Count | Should -Be ($number - 1) -Because 'an empty file is not a pack yet'
            Set-Content -LiteralPath $file -Value $page.example.text

            foreach ($text in $page.example.requests.en, $page.example.requests.fr) {
                $text
                $plan = (Send-UserPackRequest @{ id = 2; method = 'ask'; params = @{ text = $text } }).result
                $plan.steps[0].action | Should -Be "$($page.example.name).show" -Because $text
                $plan.status | Should -Be 'Ready' -Because $text
            }
            $null = Send-UserPackRequest @{ id = 3; method = 'simulate'; params = @{ id = $plan.id } }
            $null = Send-UserPackRequest @{ id = 4; method = 'approve'; params = @{ id = $plan.id } }
            (Send-UserPackRequest @{ id = 5; method = 'run'; params = @{ id = $plan.id } }).result.status | Should -Be 'Completed' -Because $text
        }
        @($asked | Sort-Object -Unique).Count | Should -Be 8
        $page = Get-UserPackPage
        $page.packs.name | Should -Be 'my-pack', 'my-pack-2', 'my-pack-3', 'my-pack-4'
        @($page.packs.error | Where-Object { $_ }) | Should -BeNullOrEmpty
    }

    It 'sees by itself a pack added, changed and taken away' {
        $empty = (Get-UserPackPage).stamp
        Set-UserPack 'clock' { param($pack) $pack.Category.en.Title = 'Clock' }
        $first = Get-UserPackPage
        $first.stamp | Should -Not -Be $empty
        (Get-UserPackPage).stamp | Should -Be $first.stamp
        (Send-UserPackRequest @{ id = 2; method = 'categories'; params = @{ language = 'en' } }).result.title | Should -Contain 'Clock'
        Set-UserPack 'clock' { param($pack) $pack.Category.en.Title = 'The time' }
        (Get-UserPackPage).stamp | Should -Not -Be $first.stamp
        (Send-UserPackRequest @{ id = 4; method = 'categories'; params = @{ language = 'en' } }).result.title | Should -Contain 'The time'
        Remove-Item -LiteralPath (Join-Path $packs 'clock') -Recurse -Force
        (Get-UserPackPage).packs | Should -BeNullOrEmpty
        (Send-UserPackRequest @{ id = 6; method = 'packs' }).result.name | Should -Be 'files'
    }

    It 'reads the packs only when a file changed' {
        Set-UserPack 'clock'
        $null = Get-UserPackPage
        InModuleScope Lambek {
            Mock Import-LambekPack { }
            1..3 | ForEach-Object { Import-LambekUserPack }
            Should -Invoke Import-LambekPack -Times 0 -Exactly
        }
    }

    It 'takes a pack away, kept in "removed", and only a pack of the user' {
        Set-UserPack 'clock'
        $file = (Get-UserPackPage).packs[0].file
        (Send-UserPackRequest @{ id = 2; method = 'userPacks'; params = @{ remove = $file } }).result.packs | Should -BeNullOrEmpty
        $file | Should -Not -Exist
        Join-Path $TestDrive 'removed/clock-*/pack.json' | Should -Exist

        $files = InModuleScope Lambek { $script:Packs['files'].Path }
        (Send-UserPackRequest @{ id = 4; method = 'userPacks'; params = @{ remove = $files } }).error.message | Should -BeLike '*not in your folder*'
        $files | Should -Exist
    }

    It 'lets a pack take the place of one that came with Lambek, better, and puts the first one back when it goes' {
        $given = (Get-UserPackPage).given
        $null = New-Item -Path $packs -ItemType Directory -Force
        $given.name | Should -Be 'files'
        Copy-Item -LiteralPath $given.folder -Destination (Join-Path $packs $given.name) -Recurse
        $page = Get-UserPackPage
        $page.packs[0].same | Should -Be 'files'
        $page.given | Should -BeNullOrEmpty
        $page.packs[0].error | Should -BeNullOrEmpty
        InModuleScope Lambek { $script:Packs['files'].Path } | Should -Not -BeLike "$packs*"

        # One more word for an action it has
        Get-UserPackAction 'zap the .log files in C:\Temp' | Should -Not -Be 'files.delete'
        $file = Join-Path $packs 'files/pack.json'
        $pack = Get-Content -LiteralPath $file -Raw | ConvertFrom-Json -AsHashtable
        $pack.Words.en['zap'] = $pack.Words.en['delete']
        $delete = $pack.Actions | Where-Object Id -EQ 'files.delete'
        $delete.Verbs = @($delete.Verbs) + 'zap'
        $pack | ConvertTo-Json -Depth 20 | Set-Content -LiteralPath $file
        $page = Get-UserPackPage
        $page.packs[0].error | Should -BeNullOrEmpty
        $page.packs[0].same | Should -BeNullOrEmpty
        InModuleScope Lambek { @($script:Packs.Keys) } | Should -Be 'files'
        Get-UserPackAction 'zap the .log files in C:\Temp' | Should -Be 'files.delete'
        Get-UserPackAction 'list the files in C:\Temp' | Should -Be 'files.list'

        # It may not make an action less risky than it is
        $delete.Risk = 'low'
        $pack | ConvertTo-Json -Depth 20 | Set-Content -LiteralPath $file
        (Get-UserPackPage).packs[0].error | Should -BeLike "*'files.delete' cannot be low risk*"
        (Send-UserPackRequest @{ id = 2; method = 'ask'; params = @{ text = 'delete the .log files in C:\Temp' } }).result.risk | Should -Not -Be 'low'

        Remove-Item -LiteralPath (Join-Path $packs 'files') -Recurse -Force
        (Get-UserPackPage).packs | Should -BeNullOrEmpty
        InModuleScope Lambek { $script:Packs['files'].Path } | Should -Not -BeLike "$packs*"
        Get-UserPackAction 'zap the .log files in C:\Temp' | Should -Not -Be 'files.delete'
    }

    It 'lets a pack add an action with the words of another one' {
        Set-UserPack 'hashes' {
            param($pack)
            $pack.Types = @{}
            $pack.Words = @{ en = @{ hash = @('s o^l') } }
            $pack.Commands = @('Get-FileHash', 'Select-Object')
            $pack.Actions[0].Verbs = @('hash')
            $pack.Actions[0].Examples = @{ en = @('hash the file C:\Temp\a.log') }
            $pack.Actions[0].Parameters = @(@{ Name = 'Path'; Entities = @('path'); Required = $true; Question = @{ en = 'Which file?' } })
            $pack.Actions[0].Template = @('Get-FileHash -LiteralPath {{Path}} | Select-Object Hash, Path')
            $pack.Actions[0].Reads = @('Path')
            $pack.Actions[0].Say = @{ en = @('hash the file', '{Path}') }
        }
        (Get-UserPackPage).packs[0].error | Should -BeNullOrEmpty
        $log = Join-Path $TestDrive 'a.log'
        Set-Content -LiteralPath $log -Value 'a'
        $plan = (Send-UserPackRequest @{ id = 2; method = 'ask'; params = @{ text = "hash the file $log" } }).result
        $plan.steps[0].action | Should -Be 'hashes.show'
        $plan.status | Should -Be 'Ready'
        Get-UserPackAction 'list the files in C:\Temp' | Should -Be 'files.list'
    }

    It 'leaves out a wrong pack, says why, and loads the others' {
        Set-UserPack 'good'
        $null = New-Item -Path (Join-Path $packs 'twin') -ItemType Directory -Force
        Copy-Item -LiteralPath (Join-Path $packs 'good/pack.json') -Destination (Join-Path $packs 'twin')
        Set-UserPack 'zother' { param($pack) $pack.Name = 'good'; $pack.Version = '9.0.0' }
        Set-UserPack 'unsafe' { param($pack) $pack.Types = @{ away = @{} }; $pack.Words = @{}; $pack.Commands = @('Remove-Item'); $pack.Actions[0].Examples = @{ en = @('empty it') }; $pack.Actions[0].Template = @('Remove-Item -Path C:\Temp') }
        $null = New-Item -Path (Join-Path $packs 'broken') -ItemType Directory -Force
        Set-Content -LiteralPath (Join-Path $packs 'broken/pack.json') -Value '{ "Name": '

        $found = @{}
        foreach ($pack in (Get-UserPackPage).packs) { $found[(Split-Path (Split-Path $pack.file -Parent) -Leaf)] = $pack }
        $found['good'].error | Should -BeNullOrEmpty
        $found['twin'].same | Should -Be 'good'
        $found['zother'].error | Should -BeLike "Another of your packs is named 'good'*"
        $found['unsafe'].error | Should -BeLike '*cannot be low risk: Remove-Item*'
        $found['broken'].error | Should -BeLike '*not valid JSON*'
        (Send-UserPackRequest @{ id = 2; method = 'packs' }).result.name | Should -Be 'files', 'good'
    }
}
