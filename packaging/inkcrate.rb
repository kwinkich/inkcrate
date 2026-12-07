cask "inkcrate" do
  version "0.1.0"
  sha256 "REPLACE_AFTER_THE_TAGGED_RELEASE"

  url "https://github.com/kwinkich/inkcrate/releases/download/v#{version}/Inkcrate-#{version}-universal.dmg"
  name "Inkcrate"
  desc "Local-first music player for macOS. No account, no cloud, no telemetry."
  homepage "https://github.com/kwinkich/inkcrate"

  depends_on macos: ">= :sonoma"

  app "Inkcrate.app"

  zap trash: [
    "~/Library/Application Support/Inkcrate",
    "~/Library/Preferences/local.inkcrate.player.plist",
  ]

  caveats <<~EOS
    Inkcrate is ad-hoc signed and not notarized. If macOS blocks the app:

      xattr -dr com.apple.quarantine /Applications/Inkcrate.app

    Or right-click the app and choose Open.
  EOS
end
