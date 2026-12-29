#ifndef ClickLiveVersion
#define ClickLiveVersion "0.4.6"
#endif
[Setup]
AppName=ClickLive
AppVersion={#ClickLiveVersion}
VersionInfoVersion={#ClickLiveVersion}.0
SetupIconFile=..\shared\brand\ClickLive.ico
DefaultDirName={localappdata}\Programs\ClickLive
PrivilegesRequired=lowest
ArchitecturesAllowed=x64compatible
ArchitecturesInstallIn64BitMode=x64compatible
OutputDir=..\dist
OutputBaseFilename=ClickLive-Setup-{#ClickLiveVersion}
Compression=lzma2
[Files]
Source: "..\dist\windows\*"; DestDir: "{app}"; Flags: recursesubdirs ignoreversion
[Icons]
Name: "{autoprograms}\ClickLive"; Filename: "{app}\ClickLive.exe"
