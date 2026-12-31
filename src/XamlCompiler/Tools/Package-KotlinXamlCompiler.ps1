param(
    [Parameter(Mandatory)] [string] $CompilerDirectory,
    [Parameter(Mandatory)] [ValidatePattern('^[0-9]+\.[0-9]+\.[0-9]+(?:-[a-zA-Z0-9.-]+)?$')] [string] $Version,
    [Parameter(Mandatory)] [string] $OutputDirectory,
    [ValidateSet('winui', 'uwp')] [string] $Framework = 'winui',
    [ValidateSet('win-x64', 'win-arm64')] [string] $HostArch = 'win-x64',
    [string[]] $WindowsSdkVersions = @('10.0.26100.0')
)
$ErrorActionPreference = 'Stop'
$repo = [IO.Path]::GetFullPath((Join-Path $PSScriptRoot '../../..'))
$compiler = (Resolve-Path -LiteralPath $CompilerDirectory).Path
$output = [IO.Path]::GetFullPath($OutputDirectory)
$packageName = if ($Framework -eq 'uwp') { "kotlin-xamlc-$Version-uwp-$HostArch" } else { "kotlin-xamlc-$Version-$HostArch" }
$stage = Join-Path $output $packageName
if (Test-Path -LiteralPath $stage) { throw "Package staging directory already exists: $stage" }
if (!(Test-Path -LiteralPath (Join-Path $compiler 'XamlCompiler.exe'))) { throw 'XamlCompiler.exe is missing.' }
& "$PSScriptRoot/Test-CompilerArchitecture.ps1" -Compiler (Join-Path $compiler 'XamlCompiler.exe') -HostArch $HostArch
New-Item -ItemType Directory -Path $stage -Force | Out-Null
Get-ChildItem -LiteralPath $compiler -File | Where-Object {
    $_.Extension -in '.dll', '.exe', '.config'
} | ForEach-Object { Copy-Item -LiteralPath $_.FullName -Destination $stage }
Copy-Item -LiteralPath (Join-Path $repo 'LICENSE') -Destination $stage
$revision = (& git -C $repo rev-parse HEAD).Trim()
if ($LASTEXITCODE -ne 0) { throw 'Cannot determine compiler source revision.' }
$files = [ordered]@{}
Get-ChildItem -LiteralPath $stage -File | Sort-Object Name | ForEach-Object {
    $files[$_.Name] = (Get-FileHash -LiteralPath $_.FullName -Algorithm SHA256).Hash.ToLowerInvariant()
}
$manifest = [ordered]@{
    schemaVersion = 1
    protocolVersion = 4
    features = @('named-elements', 'events', 'compiled-bindings', 'templates', 'phased-bindings', 'deferred-elements', 'properties', 'field-modifier', 'conditionals')
    version = $Version
    host = $HostArch
    sourceRevision = $revision
    upstreamRepository = 'https://github.com/microsoft/microsoft-ui-xaml'
    upstreamRevision = '1b5b1a0ccc05ce5c8b5931dc303666975b57f498'
    executable = 'XamlCompiler.exe'
    execution = @{ kind = 'executable'; arguments = @('input.json', 'output.json') }
    runtime = @{ kind = 'net-framework'; minimumVersion = '4.7.2'; minimumRelease = 461808 }
    compatibility = if ($Framework -eq 'uwp') { @{
        frameworks = @('uwp')
        windowsSdkVersions = $WindowsSdkVersions
        genXbfHost = $HostArch
    } } else { @{
        frameworks = @('winui')
        windowsAppSdk = @('2.7.2')
        winuiPackage = 'Microsoft.WindowsAppSDK.WinUI'
        winuiVersions = @('2.7.2')
        genXbfHost = $HostArch
    } }
    genXbf = if ($Framework -eq 'uwp') { 'Provided by the selected Windows SDK XamlCompiler directory' } else { 'Provided by the selected Microsoft.WindowsAppSDK.WinUI NuGet package' }
    files = $files
}
$manifest | ConvertTo-Json -Depth 5 | Set-Content -LiteralPath (Join-Path $stage 'kotlin-xamlc.json') -Encoding utf8NoBOM
$archive = Join-Path $output "$packageName.zip"
Compress-Archive -Path (Join-Path $stage '*') -DestinationPath $archive
$hash = (Get-FileHash -LiteralPath $archive -Algorithm SHA256).Hash.ToLowerInvariant()
"$hash  $packageName.zip" | Set-Content -LiteralPath "$archive.sha256" -Encoding ascii
Write-Output $archive
