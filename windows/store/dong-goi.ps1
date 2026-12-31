# Đóng gói cho Microsoft Store: <Out>.msix và <Out>.msixupload, tệp thứ hai là tệp tải lên Partner Center.
#   windows\store\dong-goi.ps1 -Source <thư mục ứng dụng đã dựng> -Version 1.6.1.0 -Out <đường dẫn, bỏ đuôi>
# Không ký: Microsoft ký lại khi duyệt. Danh tính lấy từ danh-tinh.json; để trống thì gói chỉ dùng để thử,
# và in ra "ready=false".
param(
  [Parameter(Mandatory)][string]$Source,
  [Parameter(Mandatory)][string]$Version,
  [Parameter(Mandatory)][string]$Out
)
$ErrorActionPreference = 'Stop'
# Store giữ số thứ tư cho mình, và không nhận gói có số đầu là 0.
if ($Version -notmatch '^[1-9]\d*\.\d+\.\d+\.0$') { throw "Store không nhận phiên bản $Version" }
if ($Version.Split('.') | Where-Object { [int]$_ -gt 65535 }) { throw "Mỗi phần của phiên bản tối đa là 65535: $Version" }

$id = Get-Content -Raw -Encoding utf8 "$PSScriptRoot\danh-tinh.json" | ConvertFrom-Json
$given = @($id.name, $id.publisher, $id.publisherDisplayName | Where-Object { $_ })
if ($given.Count -notin 0, 3) { throw 'danh-tinh.json phải điền đủ cả ba giá trị, hoặc để trống cả ba' }
$ready = $given.Count -eq 3
if (-not $ready) {
  $id = [pscustomobject]@{ name = 'HiTechCloud.Thu'; publisher = 'CN=HiTechCloud Thu'; publisherDisplayName = 'HiTechCloud' }
}

$kit = Get-ChildItem "${env:ProgramFiles(x86)}\Windows Kits\10\bin\10.*\x64\makeappx.exe" |
  Sort-Object { [version]$_.Directory.Parent.Name } | Select-Object -Last 1
if (-not $kit) { throw 'Chưa cài Windows SDK' }
$kit = $kit.DirectoryName
function Run($tool) {
  & "$kit\$tool" @args | Out-Host
  if ($LASTEXITCODE -ne 0) { throw "$tool lỗi $LASTEXITCODE" }
}

$work = Join-Path ([IO.Path]::GetTempPath()) "store-$([guid]::NewGuid())"
$layout = "$work\goi"
New-Item -ItemType Directory $layout | Out-Null
try {
  Copy-Item "$Source\*" $layout -Recurse
  Copy-Item "$PSScriptRoot\Assets" $layout -Recurse
  $xml = Get-Content -Raw -Encoding utf8 "$PSScriptRoot\AppxManifest.xml"
  $values = @{ NAME = $id.name; PUBLISHER = $id.publisher; PUBLISHERDISPLAYNAME = $id.publisherDisplayName; VERSION = $Version }
  foreach ($k in $values.Keys) { $xml = $xml.Replace("@$k@", [Security.SecurityElement]::Escape($values[$k])) }
  if ($xml -match '@[A-Z]+@') { throw "Còn chỗ chưa điền: $($Matches[0])" }
  [IO.File]::WriteAllText("$layout\AppxManifest.xml", $xml)
  Run makepri.exe createconfig /cf "$work\pri.xml" /dq en-US /pv 10.0.0 /o
  # Mọi ảnh vào một tệp resources.pri. Mặc định công cụ tách riêng từng cỡ, chỉ dùng cho gói .msixbundle.
  $pri = [xml](Get-Content -Raw "$work\pri.xml")
  $pri.resources.SelectNodes('packaging') | ForEach-Object { [void]$pri.resources.RemoveChild($_) }
  $pri.Save("$work\pri.xml")
  Run makepri.exe new /pr $layout /cf "$work\pri.xml" /mn "$layout\AppxManifest.xml" /of "$layout\resources.pri" /o
  Run makeappx.exe pack /d $layout /p "$Out.msix" /o
  Remove-Item "$Out.msixupload", "$Out.zip" -ErrorAction Ignore
  Compress-Archive "$Out.msix" "$Out.zip" -CompressionLevel NoCompression
  Move-Item "$Out.zip" "$Out.msixupload"
} finally {
  Remove-Item $work -Recurse -Force
}
"ready=$($ready.ToString().ToLower())"
if ($env:GITHUB_OUTPUT) { "ready=$($ready.ToString().ToLower())" >> $env:GITHUB_OUTPUT }
