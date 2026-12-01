conf=~/.wireguard/machport.conf
[ -f $conf ] || { echo "no vpn config yet, run: ansible-playbook vpn.yml"; exit 1; }
if [ "$1" = "--stop" ]; then
  sudo wg-quick down $conf 2> /dev/null && echo "vpn stopped" || echo "vpn not running"
  exit 0
fi
sudo wg-quick up $conf 2> /dev/null && echo "vpn started" || echo "vpn already running, use --stop flag to stop"
