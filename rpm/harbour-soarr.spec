Name:       harbour-soarr
Summary:    Native manager for your *arr stack
Version:    0.7.1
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
Soarr manages Sonarr, Radarr, Lidarr, Whisparr, Chaptarr, Mylar3, Tankarr,
Prowlarr, Jackett, Newznab indexers, Bazarr, Seerr, Tautulli, Tracearr, SABnzbd,
NZBGet, qBittorrent, Transmission, Deluge, rTorrent, Proxmox and Unraid
from Sailfish OS, and opens your other services (Plex, Home Assistant,
...). Talks only to your own servers.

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
