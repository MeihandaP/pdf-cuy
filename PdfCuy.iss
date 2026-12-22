; Skrip Inno Setup untuk PDF CUY
; Letakkan file ini satu folder dengan:
;   PDF CUY.exe, PdfSharp.dll, pdf-cuy.ico
; Compile dengan Inno Setup (Build > Compile). Hasil: folder Output\PDF-CUY-Setup.exe

#define MyAppName "PDF CUY"
#define MyAppVersion "3.0"
#define MyAppExe "PDF CUY.exe"

[Setup]
AppName={#MyAppName}
AppVersion={#MyAppVersion}
AppPublisher=Meihanda
DefaultDirName={autopf}\PDF CUY
DefaultGroupName={#MyAppName}
OutputBaseFilename=PDF-CUY-Setup
SetupIconFile=pdf-cuy.ico
UninstallDisplayIcon={app}\pdf-cuy.ico
Compression=lzma
SolidCompression=yes
PrivilegesRequired=lowest
DisableProgramGroupPage=yes
WizardStyle=modern

[Tasks]
Name: "desktopicon"; Description: "Buat ikon di desktop"; GroupDescription: "Pintasan:"

[Files]
Source: "PDF CUY.exe"; DestDir: "{app}"; Flags: ignoreversion
Source: "PdfSharp.dll"; DestDir: "{app}"; Flags: ignoreversion
Source: "pdf-cuy.ico"; DestDir: "{app}"; Flags: ignoreversion

[Icons]
Name: "{group}\{#MyAppName}"; Filename: "{app}\{#MyAppExe}"; WorkingDir: "{app}"; IconFilename: "{app}\pdf-cuy.ico"
Name: "{autodesktop}\{#MyAppName}"; Filename: "{app}\{#MyAppExe}"; WorkingDir: "{app}"; IconFilename: "{app}\pdf-cuy.ico"; Tasks: desktopicon

[Code]
// Mengecek apakah Ghostscript (gswin64c.exe) sudah terpasang di Program Files.
function IsGhostscriptInstalled(): Boolean;
var
  FindRec: TFindRec;
  Base: String;
begin
  Result := False;
  Base := ExpandConstant('{commonpf64}') + '\gs\';
  if FindFirst(Base + '*', FindRec) then
  begin
    try
      repeat
        if ((FindRec.Attributes and 16) <> 0) and (FindRec.Name <> '.') and (FindRec.Name <> '..') then
          if FileExists(Base + FindRec.Name + '\bin\gswin64c.exe') then
            Result := True;
      until Result or (not FindNext(FindRec));
    finally
      FindClose(FindRec);
    end;
  end;
end;

function InitializeSetup(): Boolean;
begin
  Result := True;
  if not IsGhostscriptInstalled() then
    MsgBox('Ghostscript belum terpasang. Pasang dulu dari ghostscript.com (versi AGPL 64-bit). ' +
           'Instalasi PDF CUY tetap bisa dilanjutkan, tetapi fitur kompresi baru berfungsi setelah Ghostscript dipasang.',
           mbInformation, MB_OK);
end;
