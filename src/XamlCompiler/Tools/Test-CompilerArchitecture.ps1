param(
    [Parameter(Mandatory)] [string] $Compiler,
    [Parameter(Mandatory)] [ValidateSet('win-x64', 'win-arm64')] [string] $HostArch
)
$ErrorActionPreference = 'Stop'
$expected = if ($HostArch -eq 'win-arm64') { 0xAA64 } else { 0x8664 }
$reader = [IO.BinaryReader]::new([IO.File]::OpenRead((Resolve-Path -LiteralPath $Compiler).Path))
try {
    if ($reader.ReadUInt16() -ne 0x5A4D) { throw "Missing MZ header in $Compiler" }
    $reader.BaseStream.Position = 0x3C
    $reader.BaseStream.Position = $reader.ReadUInt32()
    if ($reader.ReadUInt32() -ne 0x4550) { throw "Missing PE signature in $Compiler" }
    $machine = $reader.ReadUInt16()
    if ($machine -ne $expected) {
        throw ('Expected {0} (0x{1:X4}), found 0x{2:X4} in {3}' -f $HostArch, $expected, $machine, $Compiler)
    }
} finally {
    $reader.Dispose()
}
