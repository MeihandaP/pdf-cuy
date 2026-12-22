# PDF CUY

Aplikasi pribadi untuk **menggabungkan dan mengompres PDF** di Windows, berjalan sepenuhnya offline.

## Fitur

- Gabung beberapa file PDF menjadi satu, dengan urutan yang bisa diatur.
- Kompres PDF dengan tiga tingkat: Tinggi, Sedang, dan Kecil.
- Pilih halaman yang tidak ingin dikompres (misalnya halaman e-Meterai).
- Animasi loading selama proses berjalan.
- Navigasi keyboard: panah Atas/Bawah untuk memilih file, Delete untuk menghapus.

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

- File hasil gabung dengan PdfSharp tidak selalu bisa dibaca kembali oleh PdfSharp. Dalam kasus itu, aplikasi otomatis beralih ke Ghostscript.
- Kompresi membuat halaman menjadi lebih kecil, tetapi tidak selalu mengurangi ukuran untuk PDF yang sudah ringan.

## Lisensi

Lihat berkas [LICENSE](LICENSE).
