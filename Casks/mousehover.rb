cask "mousehover" do
  version "0.1.0"
  sha256 "c0fca30337c998e005b277c1091b074964b5ccb0532f44465ac41b9dcecba080"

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
