# The two scripts of a release day. Neither is part of the tool.

BeforeAll {
    . (Join-Path -Path $PSScriptRoot -ChildPath 'TestHelpers.ps1')
    $root = Get-TestRepositoryRoot
    $dateScript = Join-Path -Path $root -ChildPath 'tools\Set-ReleaseDate.ps1'
    $files = @('CHANGELOG.md', 'README.md', 'ROADMAP.md')

    function New-TestReleaseFolder {
        # A small copy with the lines that hold the day, and nothing of this repository.
        param([string]$Readme = "Status: version 9.8.7, not released yet. More.`r`n")
        $folder = Join-Path -Path $TestDrive -ChildPath ([guid]::NewGuid().ToString('N'))
        [void](New-Item -ItemType Directory -Path (Join-Path -Path $folder -ChildPath 'src\M365ChecklistReader') -Force)
        $utf8 = New-Object -TypeName System.Text.UTF8Encoding -ArgumentList $false
        [System.IO.File]::WriteAllText("$folder\src\M365ChecklistReader\M365ChecklistReader.psd1", "@{ ModuleVersion = '9.8.7' }", $utf8)
        [System.IO.File]::WriteAllText("$folder\CHANGELOG.md", "# Changelog`r`n`r`n## 9.8.7 (Not released yet)`r`n`r`nText.`r`n`r`n## 9.8.6 (1 May 2026)`r`n", $utf8)
        [System.IO.File]::WriteAllText("$folder\README.md", $Readme, $utf8)
        [System.IO.File]::WriteAllText("$folder\ROADMAP.md", "Dates. Last updated 1 May 2026.`r`n`r`n- **9.8.7**, not released yet. Text.`r`n- **9.8.6**, 1 May 2026. Text.`r`n", $utf8)
        return $folder
    }
}

Describe 'The day of a release' {
    It 'is set in all three files with one command, in English, and changes nothing else' {
        $folder = New-TestReleaseFolder
        $before = [System.Threading.Thread]::CurrentThread.CurrentCulture
        try {
            [System.Threading.Thread]::CurrentThread.CurrentCulture = 'fr-FR'
            & $dateScript -Date '2027-02-03' -Root $folder | Out-Null
        }
        finally { [System.Threading.Thread]::CurrentThread.CurrentCulture = $before }
        [System.IO.File]::ReadAllText("$folder\CHANGELOG.md") | Should -BeExactly "# Changelog`r`n`r`n## 9.8.7 (3 February 2027)`r`n`r`nText.`r`n`r`n## 9.8.6 (1 May 2026)`r`n"
        [System.IO.File]::ReadAllText("$folder\README.md") | Should -BeExactly "Status: version 9.8.7, 3 February 2027. More.`r`n"
        [System.IO.File]::ReadAllText("$folder\ROADMAP.md") | Should -BeExactly "Dates. Last updated 3 February 2027.`r`n`r`n- **9.8.7**, 3 February 2027. Text.`r`n- **9.8.6**, 1 May 2026. Text.`r`n"
    }
    It 'finds its own repository when it is started as a file, without -Root' {
        $folder = New-TestReleaseFolder
        [void](New-Item -ItemType Directory -Path "$folder\tools")
        Copy-Item -LiteralPath $dateScript -Destination "$folder\tools"
        & (Get-Process -Id $PID).Path -NoProfile -NonInteractive -ExecutionPolicy Bypass -File "$folder\tools\Set-ReleaseDate.ps1" -Date '2027-02-03' | Out-Null
        $LASTEXITCODE | Should -Be 0
        [System.IO.File]::ReadAllText("$folder\README.md") | Should -BeExactly "Status: version 9.8.7, 3 February 2027. More.`r`n"
    }
    It 'is not set at all when one file does not have its line, or when it was set before' {
        $folder = New-TestReleaseFolder -Readme 'Status: something else.'
        $hash = @($files | ForEach-Object { (Get-FileHash -LiteralPath "$folder\$_").Hash }) -join ','
        { & $dateScript -Date '2027-02-03' -Root $folder } | Should -Throw '*README.md*'
        (@($files | ForEach-Object { (Get-FileHash -LiteralPath "$folder\$_").Hash }) -join ',') | Should -BeExactly $hash
        $folder = New-TestReleaseFolder
        & $dateScript -Date '2027-02-03' -Root $folder | Out-Null
        { & $dateScript -Date '2027-02-04' -Root $folder } | Should -Throw '*CHANGELOG.md*'
    }
    It 'must be a real day, written as year, month and day: <Day>' -ForEach @(@{ Day = '27/12/2026' }, @{ Day = '2026-02-30' }, @{ Day = 'tomorrow' }) {
        { & $dateScript -Date $Day -Root (New-TestReleaseFolder) } | Should -Throw '*year-month-day*'
    }
}

Describe 'The package of a release' {
    BeforeAll {
        $package = Get-Content -LiteralPath (Join-Path -Path $root -ChildPath 'tools\New-ReleasePackage.ps1') -Raw
    }
    It 'takes the version and the lowest module versions from the commit, not from the working folder' {
        $package | Should -Match 'src/M365ChecklistReader/M365ChecklistReader\.psd1'
        $package | Should -Match 'src/M365ChecklistReader/Private/Collect/Connect\.ps1'
        $package | Should -Not -Match 'Import-PowerShellDataFile'
        $package | Should -Not -Match "'[23] or later'"
    }
    It 'refuses a version that has no day yet' {
        $package | Should -Match 'throw "Version \$version has no day in CHANGELOG\.md'
    }
}
