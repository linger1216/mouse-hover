cask "mousehover" do
  version "0.1.0"
  sha256 "6e23290081239380f16f5965c82de9ee4450861b693fb2d83cef14bf14e2ec09"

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
