# Jalankan dari terminal PowerShell. Gunakan akun pasien fiktif yang terkonfirmasi.
$ErrorActionPreference = 'Stop'
$configPath = Join-Path $PSScriptRoot '../config/supabase.local.json'
$config = Get-Content -Raw -LiteralPath $configPath | ConvertFrom-Json
$url = $config.SUPABASE_URL.TrimEnd('/')
$key = $config.SUPABASE_PUBLISHABLE_KEY
if (-not $url.StartsWith('https://') -or -not $key) {
    throw 'Lengkapi URL HTTPS dan key publik di config/supabase.local.json.'
}

Write-Host "Uji koneksi DentEasy ke $url"
$email = Read-Host 'Email pasien demo'
$password = Read-Host 'Password pasien demo' -AsSecureString
$credential = [pscredential]::new($email, $password)
$headers = @{ apikey = $key }
try {
    $body = @{ email = $email; password = $credential.GetNetworkCredential().Password } | ConvertTo-Json
    $session = Invoke-RestMethod -Method Post -Uri "$url/auth/v1/token?grant_type=password" -Headers $headers -ContentType 'application/json' -Body $body
    $headers.Authorization = "Bearer $($session.access_token)"
    $services = Invoke-RestMethod -Uri "$url/rest/v1/services?select=name,price,duration_minutes&order=id" -Headers $headers
    if ($services.Count -eq 0) { throw 'Login berhasil, tetapi katalog kosong. Periksa seed dan RLS.' }
    $services | Format-Table name, price, duration_minutes
    Write-Host "Auth dan Data API berhasil. Jumlah layanan aktif: $($services.Count)."
} finally {
    if ($headers.ContainsKey('Authorization')) {
        Invoke-RestMethod -Method Post -Uri "$url/auth/v1/logout?scope=local" -Headers $headers | Out-Null
    }
    $password.Dispose()
}
