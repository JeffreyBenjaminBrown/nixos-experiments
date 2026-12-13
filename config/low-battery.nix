{ pkgs, ... }:

# Two low-battery behaviors:
#  1. Suspend when discharging at or below suspendBelow percent.
#  2. Paint the LightDM login background red, with "battery: N%" on it,
#     whenever the battery is below warnBelow percent.
#
# PITFALL: The greeter reads its background image only when it starts,
# so the red screen appears on logout, user switch, or a LightDM lock,
# not live while you stare at an already-open greeter.

let
  suspendBelow = 20;
  warnBelow = 40;
  bgDir = "/var/lib/lowbat";
  bg = "${bgDir}/login-bg.png";

  # Sets $bat, $cap and $status, or exits quietly if there is no battery.
  readBattery = ''
    bat=$(ls -d /sys/class/power_supply/BAT* 2>/dev/null | head -n1)
    [ -n "$bat" ] || exit 0
    cap=$(cat "$bat/capacity")
    status=$(cat "$bat/status")
  '';
in
{
  # --- 1. Suspend at low battery ---
  # (UPower's CriticalPowerAction cannot suspend, only
  # PowerOff, Hibernate or HybridSleep, hence this timer.)
  systemd.services.low-battery-suspend = {
    serviceConfig.Type = "oneshot";
    script = readBattery + ''
      if [ "$status" = "Discharging" ] && [ "$cap" -le ${toString suspendBelow} ]; then
        systemctl suspend
      fi
    '';
  };
  systemd.timers.low-battery-suspend = {
    wantedBy = [ "timers.target" ];
    timerConfig = {
      OnBootSec = "1min";
      OnUnitActiveSec = "1min";
    };
  };

  # --- 2. Red login screen at low battery ---
  services.xserver.displayManager.lightdm.background = bg;

  systemd.tmpfiles.rules = [ "d ${bgDir} 0755 root root -" ];

  systemd.services.login-battery-bg = {
    serviceConfig.Type = "oneshot";
    path = [ pkgs.imagemagick ];
    wantedBy = [ "multi-user.target" ];
    before = [ "display-manager.service" ]; # image exists when the greeter first starts
    script = readBattery + ''
      tmp=${bg}.tmp.png

      if [ "$cap" -lt ${toString warnBelow} ]; then
        magick -size 1920x1080 xc:red \
          -font ${pkgs.dejavu_fonts}/share/fonts/truetype/DejaVuSans.ttf \
          -gravity center -pointsize 110 -fill white \
          -annotate 0 "battery: $cap%" "$tmp"
      else
        magick -size 1920x1080 xc:'#2b2b2b' "$tmp"
      fi

      chmod 644 "$tmp"
      mv "$tmp" ${bg}
    '';
  };
  systemd.timers.login-battery-bg = {
    wantedBy = [ "timers.target" ];
    timerConfig = {
      OnBootSec = "1min";
      OnUnitActiveSec = "1min";
    };
  };
}
