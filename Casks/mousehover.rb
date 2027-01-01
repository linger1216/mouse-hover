cask "mousehover" do
  version "0.1.1"
  sha256 "be9325ac12a21a8c300768bdc17dc49adfc4abb8185daaffe670cd653836c57d"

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
