[Setup]
AppName=ClickLive
AppVersion=0.4.5
SetupIconFile=..\shared\brand\ClickLive.ico
DefaultDirName={localappdata}\Programs\ClickLive
PrivilegesRequired=lowest
ArchitecturesAllowed=x64compatible
ArchitecturesInstallIn64BitMode=x64compatible
OutputDir=..\dist
OutputBaseFilename=ClickLive-Setup
Compression=lzma2
[Files]
Source: "..\dist\windows\*"; DestDir: "{app}"; Flags: recursesubdirs ignoreversion
[Icons]
Name: "{autoprograms}\ClickLive"; Filename: "{app}\ClickLive.exe"
