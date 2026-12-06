cask "baro" do
  version "1.6.4"
  sha256 "dd1f3d93dd9e5f06b0e1bde2c77f3787e0b842c7460627773c7726b4fb9d1d14"

  url "https://github.com/seaskyx2/Baro/releases/download/v#{version}/Baro-v#{version}-macOS-arm64.zip"
  name "Baro"
  desc "Pure read-only, zero-intrusion system status monitor for macOS"
  homepage "https://github.com/seaskyx2/Baro"

  depends_on arch: :arm64
  depends_on macos: ">= :sequoia"

  app "Baro.app"

  postflight do
    system_command "/usr/bin/xattr", args: ["-cr", "#{appdir}/Baro.app"]
  end

  zap trash: [
    "~/Library/Preferences/com.baro.monitor.plist"
  ]
end
