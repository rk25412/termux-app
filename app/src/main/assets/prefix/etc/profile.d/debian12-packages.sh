# Installed by the app, which replaces changes to this file.
# The official Termux packages only work in the com.termux app, so do not download them.

_debian12_no_packages() {
	echo "Termux packages can't be installed in this app, since they are built for com.termux." >&2
	echo "Install packages in Debian instead: ./start.sh \"apt install <package>\"" >&2
	return 1
}

pkg() {
	case "${1-}" in
		add|i|in|ins*|rei*|se*|upd*|up|upg*) _debian12_no_packages ;;
		*) command pkg "$@" ;;
	esac
}

apt() {
	case "${1-}" in
		install)
			# Local .deb files are fine
			case "${2-}" in ./*|/*) command apt "$@" ;; *) _debian12_no_packages ;; esac ;;
		update|upgrade|full-upgrade|search|reinstall) _debian12_no_packages ;;
		*) command apt "$@" ;;
	esac
}
