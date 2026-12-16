cask "pacer" do
  version "1.5.1"
  sha256 "7b633a614c25918b0082ed43eb3a9e25ece5a83d253e5d5a6435447b97b0d029"

  url "https://github.com/yaheshmaheshwaran/pacer-app/releases/download/v#{version}/Pacer-#{version}.dmg"
  name "Pacer"
  desc "Menu bar monitor for Claude Pro and Max usage limits"
  homepage "https://yaheshmaheshwaran.github.io/pacer-app/"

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
