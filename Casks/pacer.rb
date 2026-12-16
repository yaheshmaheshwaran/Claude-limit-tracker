cask "pacer" do
  version "1.4.0"
  sha256 "8b8cb1876ce088419aa3e02ca498da20932eaafd349b65f8a8122651bcd843e1"

  url "https://github.com/yaheshmaheshwaran/Claude-limit-tracker/releases/download/v#{version}/Pacer-#{version}.dmg"
  name "Pacer"
  desc "Menu bar monitor for Claude Pro and Max usage limits"
  homepage "https://yaheshmaheshwaran.github.io/Claude-limit-tracker/"

  livecheck do
    url :url
    strategy :github_latest
  end

  auto_updates true
  depends_on macos: ">= :sonoma"

  app "Pacer.app"

  uninstall quit: "com.yahesh.claudepulse"

  zap trash: [
    "~/Library/Application Support/ClaudePulse",
    "~/Library/Caches/com.yahesh.claudepulse",
    "~/Library/Containers/com.yahesh.claudepulse.widget",
    "~/Library/Group Containers/SYFN8ZQGV3.com.yahesh.claudepulse",
    "~/Library/HTTPStorages/com.yahesh.claudepulse",
    "~/Library/Preferences/com.yahesh.claudepulse.plist",
  ]

  caveats <<~EOS
    Pacer is free and signed with a free Apple certificate, so it is not notarized.
    The first time you open it, macOS blocks it: open
      System Settings › Privacy & Security
    and click "Open Anyway". After that, Pacer updates itself.

    Pacer needs Claude Code installed and signed in once (run: claude).

    If you installed the status-line feed, remove it in Pacer › Settings › Data
    before uninstalling.
  EOS
end
