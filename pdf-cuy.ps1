#requires -Version 5.1
<#
PDF CUY - gabung dan kompres PDF.
Gabung memakai PdfSharp (dengan fallback ke Ghostscript jika gagal membaca file).
Kompres dan pengambilan halaman memakai Ghostscript.
Letakkan PdfSharp.dll dan pdf-cuy.ico di folder yang sama dengan script / exe ini.

Jalankan (versi script):
  powershell -STA -ExecutionPolicy Bypass -File .\pdf-cuy.ps1
#>
param(
    [string[]]$Files
)

# ---------- Wajib STA untuk dialog Windows Forms ----------
if ([System.Threading.Thread]::CurrentThread.ApartmentState -ne 'STA') {
    Write-Host 'Jalankan dengan parameter -STA, contoh: powershell -STA -ExecutionPolicy Bypass -File .\pdf-cuy.ps1'
    exit 1
}

# ---------- Lokasi folder aplikasi (script maupun exe) ----------
$appDir = if ($PSScriptRoot) { $PSScriptRoot } else { [System.AppDomain]::CurrentDomain.BaseDirectory }

# ---------- Muat assembly ----------
Add-Type -AssemblyName System.Windows.Forms
Add-Type -AssemblyName System.Drawing

$dllItem = Get-ChildItem -Path $appDir -Recurse -Filter 'PdfSharp.dll' | Select-Object -First 1
if ($dllItem) {
    Add-Type -Path $dllItem.FullName
}

$script:gsPath = $null
$script:overlayText = 'Memproses...'
$script:animStart = [DateTime]::Now
$script:animT = 0.0

# ---------- Easing ----------
function Ease-InOutCubic([double]$x) {
    if ($x -lt 0.5) { return 4.0 * $x * $x * $x }
    return 1.0 - [math]::Pow(-2.0 * $x + 2.0, 3) / 2.0
}

function Ease-OutCubic([double]$x) {
    return 1.0 - [math]::Pow(1.0 - $x, 3)
}

# ---------- Utilitas ----------
function Write-Log([string]$msg) {
    $txtLog.AppendText($msg + [Environment]::NewLine)
    $script:overlayText = $msg.Trim()
    [System.Windows.Forms.Application]::DoEvents()
}

# "2, 4-6" -> @(2,4,5,6)
function Parse-Pages([string]$Text) {
    $pages = New-Object System.Collections.Generic.List[int]
    foreach ($part in ($Text -split '[,; ]+' | Where-Object { $_ })) {
        if ($part -match '^(\d+)-(\d+)$') {
            $pages.AddRange([int[]]([int]$matches[1]..[int]$matches[2]))
        }
        elseif ($part -match '^\d+$') {
            $pages.Add([int]$part)
        }
    }
    return ,$pages.ToArray()
}

function Find-Ghostscript {
    $cmd = Get-Command gswin64c -ErrorAction SilentlyContinue
    if ($cmd) { return $cmd.Source }
    $found = Get-ChildItem 'C:\Program Files\gs\*\bin\gswin64c.exe' -ErrorAction SilentlyContinue |
        Sort-Object FullName -Descending | Select-Object -First 1
    if ($found) { return $found.FullName }
    return $null
}

function Quote-Path([string]$p) {
    return '"' + $p + '"'
}

# Menjalankan Ghostscript tanpa memblokir UI. Animasi tetap berjalan
# karena message loop tetap diproses di dalam loop tunggu ini.
function Invoke-Ghostscript([string]$ArgLine, [string]$StatusText) {
    $proc = Start-Process -FilePath $script:gsPath -ArgumentList $ArgLine -PassThru -WindowStyle Hidden
    $sw = [System.Diagnostics.Stopwatch]::StartNew()
    while (-not $proc.HasExited) {
        $script:overlayText = $StatusText + ' ' + [int]$sw.Elapsed.TotalSeconds + ' detik'
        [System.Windows.Forms.Application]::DoEvents()
        Start-Sleep -Milliseconds 30
    }
    return $proc.ExitCode
}

# Jumlah halaman dibaca oleh Ghostscript sendiri
function Get-PdfPageCount([string]$Path) {
    $p = $Path -replace '\\', '/'
    $ps = "($p) (r) file runpdfbegin pdfpagecount = quit"
    $output = & $script:gsPath -q -dNODISPLAY -dNOSAFER -c $ps 2>&1
    $line = $output | Where-Object { "$_".Trim() -match '^\d+$' } | Select-Object -Last 1
    if (-not $line) { throw 'Gagal membaca jumlah halaman PDF.' }
    return [int]("$line".Trim())
}

# Gabung dengan Ghostscript (dipakai jika PdfSharp gagal membaca file)
function Merge-WithGhostscript([string[]]$Paths, [string]$OutputPath) {
    $inputs = ($Paths | ForEach-Object { Quote-Path $_ }) -join ' '
    $argLine = '-sDEVICE=pdfwrite -dPDFSETTINGS=/prepress -dNOPAUSE -dBATCH -dQUIET "-sOutputFile=' + $OutputPath + '" ' + $inputs
    $code = Invoke-Ghostscript $argLine 'Menggabungkan dengan Ghostscript...'
    if ($code -ne 0 -or -not (Test-Path -LiteralPath $OutputPath)) {
        throw 'Ghostscript gagal menggabungkan file.'
    }
}

# Gabung dengan PdfSharp; jika gagal (misalnya file hasil Ghostscript), pakai Ghostscript
function Merge-Pdf([string[]]$Paths, [string]$OutputPath) {
    try {
        if (-not ([System.Management.Automation.PSTypeName]'PdfSharp.Pdf.PdfDocument').Type) {
            throw 'PdfSharp tidak tersedia.'
        }
        $out = New-Object PdfSharp.Pdf.PdfDocument
        foreach ($p in $Paths) {
            $src = [PdfSharp.Pdf.IO.PdfReader]::Open($p, [PdfSharp.Pdf.IO.PdfDocumentOpenMode]::Import)
            for ($i = 0; $i -lt $src.PageCount; $i++) {
                [void]$out.AddPage($src.Pages[$i])
            }
            [System.Windows.Forms.Application]::DoEvents()
        }
        $out.Save($OutputPath)
    }
    catch {
        Write-Log 'PdfSharp tidak bisa membaca sebagian file. Beralih ke Ghostscript...'
        Merge-WithGhostscript $Paths $OutputPath
    }
}

# Kompres dengan Ghostscript. Halaman di $KeepPages diambil dari file asli.
function Compress-Pdf([string]$InputPath, [string]$OutputPath, [string]$PdfSetting, [int[]]$KeepPages) {
    $tmpDir = Join-Path $env:TEMP ('pdfcuy_' + [guid]::NewGuid().ToString('N'))
    New-Item -ItemType Directory -Path $tmpDir | Out-Null

    try {
        $tmpComp = Join-Path $tmpDir 'comp.pdf'
        $argComp = '-sDEVICE=pdfwrite -dCompatibilityLevel=1.5 -dPDFSETTINGS=' + $PdfSetting +
                   ' -dNOPAUSE -dBATCH -dQUIET "-sOutputFile=' + $tmpComp + '" ' + (Quote-Path $InputPath)
        $code = Invoke-Ghostscript $argComp 'Mengompres...'
        if ($code -ne 0 -or -not (Test-Path -LiteralPath $tmpComp)) {
            throw 'Ghostscript gagal mengompres file.'
        }

        if ($KeepPages.Count -eq 0) {
            Copy-Item -LiteralPath $tmpComp -Destination $OutputPath -Force
            return
        }

        # Susun ulang per halaman: halaman yang dikecualikan dari file asli, sisanya dari hasil kompres
        $n = Get-PdfPageCount $InputPath
        $segs = New-Object System.Collections.Generic.List[string]
        for ($i = 1; $i -le $n; $i++) {
            $keepThis = $KeepPages -contains $i
            $src     = if ($keepThis) { $InputPath } else { $tmpComp }
            $setting = if ($keepThis) { '/prepress' } else { $PdfSetting }
            $seg = Join-Path $tmpDir ('p' + $i + '.pdf')

            $argSeg = '-sDEVICE=pdfwrite -dPDFSETTINGS=' + $setting +
                      ' -dNOPAUSE -dBATCH -dQUIET -dFirstPage=' + $i + ' -dLastPage=' + $i +
                      ' "-sOutputFile=' + $seg + '" ' + (Quote-Path $src)
            $code = Invoke-Ghostscript $argSeg ('Menyusun hal ' + $i + ' dari ' + $n + '...')
            if ($code -ne 0 -or -not (Test-Path -LiteralPath $seg)) {
                throw "Gagal menyusun halaman $i."
            }
            $label = if ($keepThis) { 'dari file asli' } else { 'terkompres' }
            Write-Log ('  Hal ' + $i + ' : ' + $label)
            $segs.Add($seg)
        }

        $inputs = ($segs | ForEach-Object { Quote-Path $_ }) -join ' '
        $argJoin = '-sDEVICE=pdfwrite -dPDFSETTINGS=/prepress -dNOPAUSE -dBATCH -dQUIET "-sOutputFile=' + $OutputPath + '" ' + $inputs
        $code = Invoke-Ghostscript $argJoin 'Menyatukan halaman...'
        if ($code -ne 0 -or -not (Test-Path -LiteralPath $OutputPath)) {
            throw 'Ghostscript gagal menyatukan halaman.'
        }
    }
    finally {
        Remove-Item -LiteralPath $tmpDir -Recurse -Force -ErrorAction SilentlyContinue
    }
}

function Write-SizeInfo([string[]]$Inputs, [string]$Output) {
    $beforeBytes = ($Inputs | ForEach-Object { (Get-Item -LiteralPath $_).Length } | Measure-Object -Sum).Sum
    $afterBytes  = (Get-Item -LiteralPath $Output).Length
    $beforeKB = [math]::Round($beforeBytes / 1KB)
    $afterKB  = [math]::Round($afterBytes / 1KB)
    Write-Log "Selesai: $beforeKB KB -> $afterKB KB"
    Write-Log "  $Output"
    if ($afterBytes -gt $beforeBytes) {
        Write-Log 'PERINGATAN: hasil lebih besar dari aslinya. Pakai file asli.'
    }
}

# ---------- GUI ----------
[System.Windows.Forms.Application]::EnableVisualStyles()

$form = New-Object System.Windows.Forms.Form
$form.Text = 'PDF CUY'
$form.ClientSize = New-Object System.Drawing.Size(624, 560)
$form.StartPosition = 'CenterScreen'
$form.FormBorderStyle = 'Sizable'
$form.MaximizeBox = $true
$form.MinimizeBox = $true
$form.KeyPreview = $true

$icoPath = Join-Path $appDir 'pdf-cuy.ico'
if (Test-Path -LiteralPath $icoPath) {
    $form.Icon = [System.Drawing.Icon]::new($icoPath)
}

$list = New-Object System.Windows.Forms.ListBox
$list.Location = New-Object System.Drawing.Point(12, 12)
$list.Size = New-Object System.Drawing.Size(600, 220)
$list.HorizontalScrollbar = $true
$list.Anchor = [System.Windows.Forms.AnchorStyles]'Top,Left,Right'
$form.Controls.Add($list)

function New-Btn([string]$Text, [int]$X, [int]$Y, [int]$W) {
    $b = New-Object System.Windows.Forms.Button
    $b.Text = $Text
    $b.Location = New-Object System.Drawing.Point($X, $Y)
    $b.Size = New-Object System.Drawing.Size($W, 28)
    $form.Controls.Add($b)
    return $b
}

$btnAdd    = New-Btn 'Tambah PDF...' 12 242 130
$btnRemove = New-Btn 'Hapus' 150 242 100
$btnUp     = New-Btn 'Naik' 258 242 90
$btnDown   = New-Btn 'Turun' 356 242 90

$lblLevel = New-Object System.Windows.Forms.Label
$lblLevel.Text = 'Tingkat kompresi:'
$lblLevel.Location = New-Object System.Drawing.Point(12, 287)
$lblLevel.AutoSize = $true
$form.Controls.Add($lblLevel)

$cmbLevel = New-Object System.Windows.Forms.ComboBox
$cmbLevel.DropDownStyle = 'DropDownList'
$cmbLevel.Location = New-Object System.Drawing.Point(160, 284)
$cmbLevel.Size = New-Object System.Drawing.Size(300, 25)
$cmbLevel.Anchor = [System.Windows.Forms.AnchorStyles]'Top,Left,Right'
[void]$cmbLevel.Items.AddRange(@('Tinggi: /printer (gambar tajam)', 'Sedang: /ebook (seimbang)', 'Kecil: /screen (ukuran terkecil)'))
$cmbLevel.SelectedIndex = 1
$form.Controls.Add($cmbLevel)

$lblKeep = New-Object System.Windows.Forms.Label
$lblKeep.Text = 'Halaman yang tidak dikompres (mis. 2 atau 1,3-4):'
$lblKeep.Location = New-Object System.Drawing.Point(12, 321)
$lblKeep.AutoSize = $true
$form.Controls.Add($lblKeep)

$txtKeep = New-Object System.Windows.Forms.TextBox
$txtKeep.Location = New-Object System.Drawing.Point(360, 318)
$txtKeep.Size = New-Object System.Drawing.Size(120, 25)
$txtKeep.Anchor = [System.Windows.Forms.AnchorStyles]'Top,Right'
$form.Controls.Add($txtKeep)

$chkMerge = New-Object System.Windows.Forms.CheckBox
$chkMerge.Text = 'Gabungkan semua file jadi satu PDF'
$chkMerge.Location = New-Object System.Drawing.Point(12, 358)
$chkMerge.AutoSize = $true
$chkMerge.Checked = $true
$form.Controls.Add($chkMerge)

$chkComp = New-Object System.Windows.Forms.CheckBox
$chkComp.Text = 'Kompres dengan Ghostscript'
$chkComp.Location = New-Object System.Drawing.Point(12, 384)
$chkComp.AutoSize = $true
$chkComp.Checked = $true
$form.Controls.Add($chkComp)

$btnRun = New-Btn 'Proses' 12 416 140

$lblStatus = New-Object System.Windows.Forms.Label
$lblStatus.Text = 'Siap.'
$lblStatus.Location = New-Object System.Drawing.Point(165, 422)
$lblStatus.AutoSize = $true
$form.Controls.Add($lblStatus)

$txtLog = New-Object System.Windows.Forms.TextBox
$txtLog.Multiline = $true
$txtLog.ReadOnly = $true
$txtLog.ScrollBars = 'Vertical'
$txtLog.Location = New-Object System.Drawing.Point(12, 474)
$txtLog.Size = New-Object System.Drawing.Size(600, 76)
$txtLog.Anchor = [System.Windows.Forms.AnchorStyles]'Top,Bottom,Left,Right'
$form.Controls.Add($txtLog)

# ---------- Overlay loading (logo :V berputar di ring) ----------
$overlay = New-Object System.Windows.Forms.Panel
$overlay.Dock = 'Fill'
$overlay.BackColor = [System.Drawing.Color]::FromArgb(240, 240, 240)
$overlay.Visible = $false
$overlay.GetType().GetProperty('DoubleBuffered', [System.Reflection.BindingFlags]'Instance,NonPublic').SetValue($overlay, $true, $null)
$form.Controls.Add($overlay)
$overlay.BringToFront()

$script:penTrack   = New-Object System.Drawing.Pen -ArgumentList ([System.Drawing.Color]::FromArgb(60, 30, 30, 30)), 2
$script:penTrail   = New-Object System.Drawing.Pen -ArgumentList ([System.Drawing.Color]::FromArgb(170, 30, 30, 30)), 4
$script:penBorder  = New-Object System.Drawing.Pen -ArgumentList ([System.Drawing.Color]::FromArgb(200, 200, 200)), 2
$script:brushWhite = New-Object System.Drawing.SolidBrush -ArgumentList ([System.Drawing.Color]::White)
$script:brushShadow = New-Object System.Drawing.SolidBrush -ArgumentList ([System.Drawing.Color]::FromArgb(45, 0, 0, 0))
$script:brushGlow  = New-Object System.Drawing.SolidBrush -ArgumentList ([System.Drawing.Color]::FromArgb(30, 30, 30, 30))
$script:brushDark  = New-Object System.Drawing.SolidBrush -ArgumentList ([System.Drawing.Color]::FromArgb(30, 30, 30))
$script:fontLogo   = New-Object System.Drawing.Font -ArgumentList 'Segoe UI', 20, ([System.Drawing.FontStyle]::Bold)
$script:fontStatus = New-Object System.Drawing.Font -ArgumentList 'Segoe UI', 11
$script:sfCenter   = New-Object System.Drawing.StringFormat
$script:sfCenter.Alignment = [System.Drawing.StringAlignment]::Center
$script:sfCenter.LineAlignment = [System.Drawing.StringAlignment]::Center

$overlay.Add_Paint({
    param($sender, $e)
    try {
        $g = $e.Graphics
        $g.SmoothingMode = [System.Drawing.Drawing2D.SmoothingMode]::AntiAlias
        $g.TextRenderingHint = [System.Drawing.Text.TextRenderingHint]::AntiAliasGridFit

        [double]$cx = $sender.ClientSize.Width / 2.0
        [double]$cy = $sender.ClientSize.Height / 2.0 - 30.0
        [double]$R = 62.0
        [double]$B = 36.0
        [double]$rnd = [math]::PI / 180.0

        [double]$p = [math]::Min(0.999999, [math]::Max(0.0, [double]$script:animT))
        [double]$ang = 0.0
        [double]$rad = 0.0
        [double]$rot = 0.0

        if ($p -lt 0.2) {
            [double]$k = Ease-InOutCubic ($p / 0.2)
            $ang = 180.0
            $rad = $R * $k
            $rot = -90.0 * $k
        }
        elseif ($p -lt 0.8) {
            [double]$k = Ease-InOutCubic (($p - 0.2) / 0.6)
            $ang = 180.0 - 180.0 * $k
            $rad = $R
            $rot = -90.0 - 180.0 * $k
        }
        else {
            [double]$k = Ease-OutCubic (($p - 0.8) / 0.2)
            $ang = 0.0
            $rad = $R * (1.0 - $k)
            $rot = -270.0 - 90.0 * $k
        }

        # Ring
        $g.DrawEllipse($script:penTrack, [single]($cx - $R), [single]($cy - $R), [single](2.0 * $R), [single](2.0 * $R))

        # Jejak lengkung, dibuat dari titik-titik garis (tanpa DrawArc)
        if ($p -ge 0.2 -and (180.0 - $ang) -gt 0.5) {
            $n = 48
            $pts = New-Object 'System.Drawing.PointF[]' ($n + 1)
            for ($i = 0; $i -le $n; $i++) {
                [double]$a = (180.0 - (180.0 - $ang) * $i / $n) * $rnd
                $x = $cx + $R * [math]::Cos($a)
                $y = $cy - $R * [math]::Sin($a)
                $pts[$i] = New-Object System.Drawing.PointF -ArgumentList ([single]$x), ([single]$y)
            }
            $g.DrawLines($script:penTrail, $pts)
        }

        # Posisi logo (sumbu y dibalik untuk layar)
        [double]$px = $cx + $rad * [math]::Cos($ang * $rnd)
        [double]$py = $cy - $rad * [math]::Sin($ang * $rnd)

        # Halo, bayangan, dan badge putih
        $g.FillEllipse($script:brushGlow,   [single]($px - $B - 8.0), [single]($py - $B - 8.0), [single](2.0 * ($B + 8.0)), [single](2.0 * ($B + 8.0)))
        $g.FillEllipse($script:brushShadow, [single]($px - $B + 3.0), [single]($py - $B + 6.0), [single](2.0 * $B), [single](2.0 * $B))
        $g.FillEllipse($script:brushWhite,  [single]($px - $B), [single]($py - $B), [single](2.0 * $B), [single](2.0 * $B))
        $g.DrawEllipse($script:penBorder,   [single]($px - $B), [single]($py - $B), [single](2.0 * $B), [single](2.0 * $B))

        # Teks :V ikut berputar bersama badge
        $state = $g.Save()
        $g.TranslateTransform([single]$px, [single]$py)
        $g.RotateTransform([single]$rot)
        $rect = New-Object System.Drawing.RectangleF -ArgumentList ([single](-$B)), ([single](-$B)), ([single](2.0 * $B)), ([single](2.0 * $B))
        $g.DrawString(':V', $script:fontLogo, $script:brushDark, $rect, $script:sfCenter)
        $g.Restore($state)

        # Status di bawah logo
        $statusRect = New-Object System.Drawing.RectangleF -ArgumentList ([single]($cx - 220.0)), ([single]($cy + $R + 36.0)), ([single]440.0), ([single]30.0)
        $g.DrawString($script:overlayText, $script:fontStatus, $script:brushDark, $statusRect, $script:sfCenter)
    }
    catch {
        # Jika gambar gagal, aplikasi tetap berjalan dan pesannya tampil di log
        $script:paintError = $_.Exception.Message
    }
})

$animTimer = New-Object System.Windows.Forms.Timer
$animTimer.Interval = 16
$animTimer.Add_Tick({
    $elapsed = ([DateTime]::Now - $script:animStart).TotalMilliseconds
    $script:animT = ($elapsed % 1800.0) / 1800.0
    $overlay.Invalidate()
})

function Show-Loading([string]$text) {
    $script:overlayText = $text
    $script:animStart = [DateTime]::Now
    $overlay.Visible = $true
    $overlay.BringToFront()
    $animTimer.Start()
}

function Hide-Loading {
    $animTimer.Stop()
    $overlay.Visible = $false
}

# Batas ukuran minimum agar tata letak tidak rusak saat jendela diperkecil
$form.MinimumSize = $form.Size

# Isi daftar dari argumen (misal dari klik kanan)
foreach ($f in @($Files)) {
    if ($f -and (Test-Path -LiteralPath $f)) {
        [void]$list.Items.Add((Resolve-Path -LiteralPath $f).Path)
    }
}

# ---------- Event ----------
$btnAdd.Add_Click({
    $dlg = New-Object System.Windows.Forms.OpenFileDialog
    $dlg.Filter = 'PDF (*.pdf)|*.pdf'
    $dlg.Multiselect = $true
    if ($dlg.ShowDialog() -eq 'OK') {
        foreach ($f in $dlg.FileNames) { [void]$list.Items.Add($f) }
        if ($list.SelectedIndex -lt 0 -and $list.Items.Count -gt 0) { $list.SelectedIndex = 0 }
    }
})

$btnRemove.Add_Click({
    $i = $list.SelectedIndex
    if ($i -ge 0) {
        $list.Items.RemoveAt($i)
        if ($list.Items.Count -gt 0) { $list.SelectedIndex = [math]::Min($i, $list.Items.Count - 1) }
    }
})

$btnUp.Add_Click({
    $i = $list.SelectedIndex
    if ($i -gt 0) {
        $item = $list.Items[$i]
        $list.Items.RemoveAt($i)
        $list.Items.Insert($i - 1, $item)
        $list.SelectedIndex = $i - 1
    }
})

$btnDown.Add_Click({
    $i = $list.SelectedIndex
    if ($i -ge 0 -and $i -lt ($list.Items.Count - 1)) {
        $item = $list.Items[$i]
        $list.Items.RemoveAt($i)
        $list.Items.Insert($i + 1, $item)
        $list.SelectedIndex = $i + 1
    }
})

# Panah Atas/Bawah memilih file, Delete menghapus file yang dipilih.
# Dinonaktifkan saat fokus berada di kotak teks atau pilihan.
$form.Add_KeyDown({
    param($sender, $e)
    if ($overlay.Visible) { return }
    $active = $form.ActiveControl
    if ($active -eq $txtKeep -or $active -eq $txtLog -or $active -eq $cmbLevel) { return }

    if ($e.KeyCode -eq 'Delete') {
        $i = $list.SelectedIndex
        if ($i -ge 0) {
            $list.Items.RemoveAt($i)
            if ($list.Items.Count -gt 0) { $list.SelectedIndex = [math]::Min($i, $list.Items.Count - 1) }
        }
        $e.Handled = $true
    }
    elseif ($e.KeyCode -eq 'Up' -or $e.KeyCode -eq 'Down') {
        if ($list.Items.Count -gt 0) {
            $i = $list.SelectedIndex
            if ($i -lt 0) {
                $new = 0
            }
            elseif ($e.KeyCode -eq 'Up') {
                $new = [math]::Max(0, $i - 1)
            }
            else {
                $new = [math]::Min($list.Items.Count - 1, $i + 1)
            }
            $list.SelectedIndex = $new
            $e.Handled = $true
        }
    }
})

$btnRun.Add_Click({
    $files = @()
    foreach ($item in $list.Items) { $files += [string]$item }
    if ($files.Count -eq 0) { Write-Log 'Belum ada file.'; return }
    if (-not $chkMerge.Checked -and -not $chkComp.Checked) { Write-Log 'Centang minimal satu aksi.'; return }

    $script:gsPath = Find-Ghostscript
    if (-not $script:gsPath -and $chkComp.Checked) {
        Write-Log 'Ghostscript tidak ditemukan. Pasang dulu dari ghostscript.com.'
        return
    }

    $keep = Parse-Pages ($txtKeep.Text)
    $settings = @('/printer', '/ebook', '/screen')
    $pdfSetting = $settings[$cmbLevel.SelectedIndex]

    $btnRun.Enabled = $false
    $form.Cursor = [System.Windows.Forms.Cursors]::WaitCursor
    Show-Loading 'Menyiapkan...'
    try {
        if ($chkMerge.Checked) {
            $sfd = New-Object System.Windows.Forms.SaveFileDialog
            $sfd.Filter = 'PDF (*.pdf)|*.pdf'
            $sfd.FileName = 'gabungan.pdf'
            Hide-Loading
            if ($sfd.ShowDialog() -ne 'OK') { return }
            Show-Loading 'Menyiapkan...'
            $target = $sfd.FileName

            Write-Log "Menggabungkan $($files.Count) file..."
            if ($chkComp.Checked) {
                $tmpMerge = Join-Path $env:TEMP ('merge_' + [guid]::NewGuid().ToString('N') + '.pdf')
                Merge-Pdf $files $tmpMerge
                Write-Log 'Mengompres...'
                Compress-Pdf $tmpMerge $target $pdfSetting $keep
                Remove-Item -LiteralPath $tmpMerge -Force -ErrorAction SilentlyContinue
                Write-SizeInfo $files $target
            }
            else {
                Merge-Pdf $files $target
                Write-Log "Selesai: $target"
            }
        }
        elseif ($chkComp.Checked) {
            foreach ($f in $files) {
                $name   = [IO.Path]::GetFileNameWithoutExtension($f)
                $target = Join-Path (Split-Path $f -Parent) ($name + '_kompres.pdf')
                Write-Log "Mengompres $(Split-Path $f -Leaf)..."
                Compress-Pdf $f $target $pdfSetting $keep
                Write-SizeInfo @($f) $target
            }
        }
        $lblStatus.Text = 'Proses selesai.'
        Write-Log 'Proses selesai.'
    }
    catch {
        $lblStatus.Text = 'Terjadi error.'
        Write-Log ('GAGAL: ' + $_.Exception.Message)
    }
    finally {
        Hide-Loading
        $form.Cursor = [System.Windows.Forms.Cursors]::Default
        $btnRun.Enabled = $true
    }
})
# ---------- Tata letak responsif ----------
# Daftar file ikut membesar mengikuti tinggi jendela.
# Tombol, pilihan, dan log tetap menempel di bagian bawah jendela.
$list.Anchor = [System.Windows.Forms.AnchorStyles]'Top,Bottom,Left,Right'
foreach ($c in @($btnAdd, $btnRemove, $btnUp, $btnDown, $lblLevel, $lblKeep, $chkMerge, $chkComp, $btnRun, $lblStatus)) {
    $c.Anchor = [System.Windows.Forms.AnchorStyles]'Bottom,Left'
}
$cmbLevel.Anchor = [System.Windows.Forms.AnchorStyles]'Bottom,Left,Right'
$txtKeep.Anchor  = [System.Windows.Forms.AnchorStyles]'Bottom,Right'
$txtLog.Anchor   = [System.Windows.Forms.AnchorStyles]'Bottom,Left,Right'

[void]$form.ShowDialog()
