# PDF CUY

A personal tool for **merging and compressing PDF files** on Windows. It runs entirely offline.

## Features

- Merge multiple PDF files into one.
- Compress PDF file size.
- Choose pages to exclude from compression (for example, e-stamp pages).

## Requirements

- Windows 10 or Windows 11.
- [Ghostscript](https://ghostscript.com/releases/gsdnld.html) 64-bit, required for compression and merging.

## Installation

1. Download `PDF-CUY-Setup.exe` from the **Releases** page.
2. Run the installer. If Windows shows a "Windows protected your PC" warning, click **More info > Run anyway**.
3. Install Ghostscript if it is not already installed.
4. Open **PDF CUY** from the Start Menu.

## Running Without the Installer

Make sure `pdf-cuy.ps1`, `pdf-cuy.ico`, and `PdfSharp.dll` are in the same folder, then run:

```
powershell -STA -ExecutionPolicy Bypass -File .\pdf-cuy.ps1
```

## Building the Executable

Using the [ps2exe](https://github.com/MScholtes/PS2EXE) module:

```powershell
Install-Module ps2exe -Scope CurrentUser
Invoke-ps2exe -inputFile .\pdf-cuy.ps1 -outputFile ".\PDF CUY.exe" -noConsole -STA -iconFile .\pdf-cuy.ico -title "PDF CUY" -version "3.0.0.0"
```

## Notes

- Merging with PdfSharp may produce files that PdfSharp cannot read back. In that case, the app automatically switches to Ghostscript.
- Compression makes pages smaller, but it does not always reduce the size of PDFs that are already optimized.

## License

See the [LICENSE](LICENSE) file.

---

# PDF CUY (Bahasa Indonesia)

Aplikasi pribadi untuk **menggabungkan dan mengompres PDF** di Windows. Aplikasi ini berjalan sepenuhnya offline.

## Fitur

- Gabung beberapa file PDF menjadi satu.
- Kompres ukuran file PDF.
- Pilih halaman yang tidak ingin dikompres (misalnya halaman e-Meterai).

## Persyaratan

- Windows 10 atau Windows 11.
- [Ghostscript](https://ghostscript.com/releases/gsdnld.html) versi 64-bit, untuk fitur kompresi dan penggabungan.

## Cara Instal

1. Unduh `PDF-CUY-Setup.exe` dari halaman **Releases**.
2. Jalankan installer. Jika muncul peringatan "Windows protected your PC", pilih **More info > Run anyway**.
3. Pasang Ghostscript jika belum terpasang.
4. Buka **PDF CUY** dari Start Menu.

## Cara Menjalankan Tanpa Installer

Pastikan file `pdf-cuy.ps1`, `pdf-cuy.ico`, dan `PdfSharp.dll` berada dalam satu folder, lalu jalankan:

```
powershell -STA -ExecutionPolicy Bypass -File .\pdf-cuy.ps1
```

## Cara Membuat Exe

Dengan modul [ps2exe](https://github.com/MScholtes/PS2EXE):

```powershell
Install-Module ps2exe -Scope CurrentUser
Invoke-ps2exe -inputFile .\pdf-cuy.ps1 -outputFile ".\PDF CUY.exe" -noConsole -STA -iconFile .\pdf-cuy.ico -title "PDF CUY" -version "3.0.0.0"
```

## Catatan

- Penggabungan dengan PdfSharp kadang menghasilkan file yang tidak bisa dibaca kembali oleh PdfSharp. Dalam kasus itu, aplikasi otomatis beralih ke Ghostscript.
- Kompresi membuat halaman menjadi lebih kecil, tetapi tidak selalu mengurangi ukuran untuk PDF yang sudah dioptimalkan.

## Lisensi

Lihat berkas [LICENSE](LICENSE).
