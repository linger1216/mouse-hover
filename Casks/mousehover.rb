cask "mousehover" do
  version "0.1.0"
  sha256 "acbcc1c7c234328dcdc9a167a18541714c423c7a34984b82e6b4840c7365e026"

  url "https://github.com/linger1216/mouse-hover/releases/download/#{version}/MouseHover-#{version}.dmg"
  name "MouseHover"
  desc "Menu bar utility that triggers per-target actions on hover"
  homepage "https://github.com/linger1216/mouse-hover"

  livecheck do
    url :url
    strategy :github_latest
  end

  auto_updates true
  depends_on macos: ">= :ventura"

  app "MouseHover.app"
end
