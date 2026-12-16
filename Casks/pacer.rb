cask "pacer" do
  version "1.5.0"
  sha256 "02498c5c693cef32f4110f153e8c7f6adcf14d75804695be9172ac528a789147"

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
