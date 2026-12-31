# Cài gói Store lên máy thử, mở, gửi liên kết rồi gỡ. Chỉ chạy trên máy CI: nó thêm chứng chỉ thử vào kho tin cậy.
#   windows\store\thu-goi.ps1 -Package <tệp .msix> -Process hitechcloud_2fa -Link 'otpauth://...'
param(
  [Parameter(Mandatory)][string]$Package,
  [Parameter(Mandatory)][string]$Process,
  [string]$Link,
  [string]$Data
)
$ErrorActionPreference = 'Stop'
if (-not $env:CI) { throw 'Chỉ chạy trên máy CI' }
# Trong PowerShell 7 trên một số máy, mô-đun Appx chỉ nạp được qua Windows PowerShell.
if ($PSVersionTable.PSEdition -eq 'Core') { Import-Module Appx -UseWindowsPowerShell -WarningAction SilentlyContinue }
function Check([string]$what, [bool]$ok) {
  if (-not $ok) { throw "hỏng: $what" }
  "đạt: $what"
}
function Count { @(Get-Process $Process -ErrorAction Ignore).Count }

$zip = [IO.Compression.ZipFile]::OpenRead((Resolve-Path $Package))
$reader = [IO.StreamReader]::new($zip.GetEntry('AppxManifest.xml').Open())
$manifest = [xml]$reader.ReadToEnd()
$reader.Dispose(); $zip.Dispose()
$name = $manifest.Package.Identity.Name

# Bản sao có chữ ký thử, để Windows chịu cài. Tệp tải lên Store giữ nguyên, không ký.
$signed = Join-Path ([IO.Path]::GetTempPath()) 'thu.msix'
Copy-Item $Package $signed -Force
$cert = New-SelfSignedCertificate -Type CodeSigningCert -Subject $manifest.Package.Identity.Publisher -CertStoreLocation Cert:\CurrentUser\My
$file = "$signed.cer"
Export-Certificate -Cert $cert -FilePath $file | Out-Null
Import-Certificate $file -CertStoreLocation Cert:\LocalMachine\TrustedPeople | Out-Null
$signtool = Get-ChildItem "${env:ProgramFiles(x86)}\Windows Kits\10\bin\10.*\x64\signtool.exe" | Select-Object -Last 1
& $signtool sign /fd SHA256 /sha1 $cert.Thumbprint $signed | Out-Host
Check 'ký thử' ($LASTEXITCODE -eq 0)

Add-AppxPackage $signed
$app = Get-AppxPackage $name
Check 'cài được' ($null -ne $app)
try {
  Start-Process "shell:AppsFolder\$($app.PackageFamilyName)!App"
  Start-Sleep 12
  Check 'mở được' ((Count) -eq 1)
  if ($Data) {
    Check "dữ liệu nằm trong thư mục của gói" (Test-Path "$env:LOCALAPPDATA\Packages\$($app.PackageFamilyName)\$Data")
  }
  if ($Link) {
    Start-Process $Link
    Start-Sleep 6
    Check 'mở liên kết chỉ gọi cửa sổ đang có' ((Count) -eq 1)
    Get-Process $Process | Stop-Process -Force
    Start-Sleep 2
    Start-Process $Link
    Start-Sleep 8
    Check 'liên kết mở được ứng dụng đang tắt' ((Count) -eq 1)
  }
} finally {
  Get-Process $Process -ErrorAction Ignore | Stop-Process -Force
  Get-WinEvent -FilterHashtable @{ LogName = 'Application'; Level = 2; StartTime = (Get-Date).AddMinutes(-3) } -ErrorAction Ignore |
    Select-Object -First 5 | ForEach-Object { $_.Message } | Out-Host
}
Remove-AppxPackage $app.PackageFullName
Check 'gỡ sạch' ($null -eq (Get-AppxPackage $name) -and -not (Test-Path "$env:LOCALAPPDATA\Packages\$($app.PackageFamilyName)\LocalState"))
