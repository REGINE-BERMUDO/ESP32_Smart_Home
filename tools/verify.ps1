param(
    [ValidateSet('Tests', 'Analysis', 'All')][string]$Mode = 'All',
    [string]$OutputDirectory = (Join-Path $env:TEMP 'esp32-smart-home-verification')
)
$ErrorActionPreference = 'Stop'
$repoRoot = Split-Path $PSScriptRoot -Parent
New-Item -ItemType Directory -Force -Path $OutputDirectory | Out-Null
$OutputDirectory = (Resolve-Path -LiteralPath $OutputDirectory).Path

function Find-Tool([string]$Name, [string]$Fallback) {
    if (Test-Path -LiteralPath $Fallback) { return $Fallback }
    $command = Get-Command $Name -ErrorAction SilentlyContinue
    if ($command) { return $command.Source }
    throw "Install $Name or add it to PATH."
}

function Invoke-Checked([string]$Program, [string[]]$Arguments) {
    Write-Output (('$ ' + $Program + ' ' + ($Arguments -join ' ')))
    & $Program @Arguments
    if ($LASTEXITCODE -ne 0) { throw "Command failed with exit $LASTEXITCODE" }
}

Push-Location $repoRoot
try {
    $node = Find-Tool 'node' 'C:/Program Files/nodejs/node.exe'
    if ($Mode -in @('Tests', 'All')) {
        Invoke-Checked $node @('--test', 'GatewayNode/test/web_ui.test.cjs')
        $gcc = Find-Tool 'gcc' 'C:/msys64/ucrt64/bin/gcc.exe'
        $gpp = Find-Tool 'g++' 'C:/msys64/ucrt64/bin/g++.exe'
        $cases = @(
            @{ Tool=$gpp; Name='stream'; Args=@('-std=c++17','-Wall','-Wextra','-Wno-unused-variable','-I','GatewayNode/test/host/include','GatewayNode/test/host/test_stream.cpp') },
            @{ Tool=$gcc; Name='ldr'; Args=@('-std=c11','-Wall','-Wextra','-Wno-unused-parameter','-I','SensorNode/test/host/include','SensorNode/test/host/test_ldr.c') },
            @{ Tool=$gpp; Name='report'; Args=@('-std=c++17','-Wall','-Wextra','-I','RelayNode/test/host/include','-I','RelayNode/include','RelayNode/test/host/test_state_reporter.cpp') }
        )
        foreach ($case in $cases) {
            $binary = Join-Path $OutputDirectory ($case.Name + '.exe')
            Invoke-Checked $case.Tool ($case.Args + @('-o', $binary))
            Invoke-Checked $binary @()
        }
    }
    if ($Mode -in @('Analysis', 'All')) {
        Invoke-Checked $node @('--check', 'GatewayNode/web/app.js')
        $cppcheck = Find-Tool 'cppcheck' 'C:/Program Files/CodeBlocks/MinGW/bin/cppcheck.exe'
        Invoke-Checked $cppcheck @('--version')
        $cases = @(
            @{ Node='GatewayNode'; Source='app_web.cpp'; Standard='c++17' },
            @{ Node='SensorNode'; Source='ldr.c'; Standard='c11' },
            @{ Node='RelayNode'; Source='state_reporter.cpp'; Standard='c++17' }
        )
        foreach ($case in $cases) {
            $source = $case.Node + '/src/' + $case.Source
            $arguments = @('--enable=warning,performance,portability','--error-exitcode=1','--suppress=missingIncludeSystem','--template={file}:{line}: {severity}: {message} [{id}]',('--std='+$case.Standard),'-Dasm(x)=',('-I'+$case.Node+'/test/host/include'),('-I'+$case.Node+'/include'))
            Invoke-Checked $cppcheck ($arguments + @($source))
        }
    }
    Write-Output 'Requested verification gates passed.'
} finally {
    Pop-Location
}
