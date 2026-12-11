param(
  [switch]$BuildApk
)

$ErrorActionPreference = "Stop"
$envFile = Join-Path $PSScriptRoot "..\.env"

if (-not (Test-Path $envFile)) {
  Write-Error "Missing root .env file at $envFile"
  exit 1
}

$vars = @{}
Get-Content $envFile | ForEach-Object {
  $line = $_.Trim()
  if ($line -and -not $line.StartsWith("#") -and $line.Contains("=")) {
    $idx = $line.IndexOf("=")
    $key = $line.Substring(0, $idx).Trim()
    $val = $line.Substring($idx + 1).Trim().Trim('"').Trim("'")
    $vars[$key] = $val
  }
}

$url = $vars["SUPABASE_URL"]
$key = $vars["SUPABASE_PUBLISHABLE_KEY"]

if ([string]::IsNullOrWhiteSpace($url) -or [string]::IsNullOrWhiteSpace($key)) {
  Write-Error "SUPABASE_URL and SUPABASE_PUBLISHABLE_KEY must be set in root .env"
  exit 1
}

# Only pass public/publishable credentials to Flutter (never SUPABASE_SECRET_KEY)
$defines = @(
  "--dart-define=SUPABASE_URL=$url",
  "--dart-define=SUPABASE_PUBLISHABLE_KEY=$key"
)

Push-Location $PSScriptRoot
try {
  if ($BuildApk) {
    flutter build apk @defines
  } else {
    flutter run @defines
  }
} finally {
  Pop-Location
}
