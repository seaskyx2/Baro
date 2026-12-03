cask "baro" do
  version "1.6.1"
  sha256 "137e2b99cd5600b60a25e317310ca8b468c47aed197210f3cf271fcf44d26c23"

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
