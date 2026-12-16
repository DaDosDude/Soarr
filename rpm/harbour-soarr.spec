Name:       harbour-soarr
Summary:    Native manager for your *arr stack
Version:    0.5.1
Release:    1
License:    GPLv3+
URL:        https://github.com/DaDosDude/Soarr
Source0:    %{name}-%{version}.tar.bz2
Requires:   sailfishsilica-qt5 >= 0.10.9
# Other services opened inside Soarr (Sailfish.WebView, Harbour-allowed; exception in docs/DEVELOPMENT.md)
Requires:   sailfish-components-webview-qt5
Requires:   sailfish-components-webview-qt5-popups
Requires:   sailfish-components-webview-qt5-pickers
BuildRequires:  pkgconfig(sailfishapp) >= 1.0.2
BuildRequires:  pkgconfig(Qt5Core)
BuildRequires:  pkgconfig(Qt5Qml)
BuildRequires:  pkgconfig(Qt5Quick)
BuildRequires:  pkgconfig(Qt5Network)
BuildRequires:  pkgconfig(Qt5DBus)
BuildRequires:  desktop-file-utils

%description
Soarr manages Sonarr, Radarr, Lidarr, Whisparr, Chaptarr, Prowlarr, Bazarr,
SABnzbd, NZBGet and qBittorrent from Sailfish OS, and opens your other
services (Plex, Home Assistant, ...). Talks only to your own servers.

%prep
%setup -q -n %{name}-%{version}

%build
%qmake5
%make_build

%install
%qmake5_install
desktop-file-install --delete-original \
  --dir %{buildroot}%{_datadir}/applications \
  %{buildroot}%{_datadir}/applications/*.desktop

%files
%defattr(-,root,root,-)
%{_bindir}/%{name}
%{_datadir}/%{name}
%{_datadir}/applications/%{name}.desktop
%{_datadir}/icons/hicolor/*/apps/%{name}.png
