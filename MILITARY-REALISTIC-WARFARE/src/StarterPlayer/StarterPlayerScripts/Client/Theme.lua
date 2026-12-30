--!nonstrict
-- ============================================================================
--  THEME — visual language of MILITARY: REALISTIC WARFARE
--  Dark tactical interface, thin borders, restrained gold accent.
-- ============================================================================

local Theme = {}

Theme.Colors = {
	Bg = Color3.fromRGB(10, 12, 14),
	BgSoft = Color3.fromRGB(16, 19, 22),
	Panel = Color3.fromRGB(20, 24, 28),
	PanelLight = Color3.fromRGB(30, 35, 40),
	PanelHover = Color3.fromRGB(42, 48, 54),
	Border = Color3.fromRGB(58, 64, 70),
	BorderLight = Color3.fromRGB(92, 100, 108),
	Text = Color3.fromRGB(235, 235, 230),
	TextDim = Color3.fromRGB(150, 154, 158),
	TextFaint = Color3.fromRGB(104, 108, 112),
	Accent = Color3.fromRGB(214, 169, 72),
	AccentDim = Color3.fromRGB(150, 118, 50),
	AccentBright = Color3.fromRGB(242, 204, 110),
	Danger = Color3.fromRGB(205, 70, 60),
	Success = Color3.fromRGB(90, 185, 115),
	Warning = Color3.fromRGB(230, 165, 60),
	Info = Color3.fromRGB(80, 150, 220),
	TeamAlpha = Color3.fromRGB(80, 140, 220),
	TeamBravo = Color3.fromRGB(220, 95, 75),
	Hostile = Color3.fromRGB(210, 60, 50),
	Extraction = Color3.fromRGB(85, 200, 125),
	Health = Color3.fromRGB(90, 200, 110),
	HealthLow = Color3.fromRGB(220, 70, 60),
	Stamina = Color3.fromRGB(220, 190, 80),
	Ammo = Color3.fromRGB(232, 204, 120),
}

Theme.CategoryColors = {
	INFO = Theme.Colors.Info,
	SUCCESS = Theme.Colors.Success,
	WARNING = Theme.Colors.Warning,
	ERROR = Theme.Colors.Danger,
	MATCHMAKING = Theme.Colors.Accent,
	PARTY = Color3.fromRGB(170, 120, 230),
	MISSION = Theme.Colors.Info,
	EXTRACTION = Theme.Colors.Extraction,
}

Theme.Fonts = {
	Title = Enum.Font.Oswald,
	Heading = Enum.Font.Oswald,
	Body = Enum.Font.GothamMedium,
	Bold = Enum.Font.GothamBold,
	Mono = Enum.Font.RobotoMono,
	Tech = Enum.Font.Michroma,
	Black = Enum.Font.GothamBlack,
}

Theme.Text = {
	Xs = 10,
	Sm = 12,
	Md = 14,
	Lg = 18,
	Xl = 24,
	Xxl = 40,
}

Theme.Radius = 4
Theme.Padding = 12

-- Base durations; multiplied by Theme.MotionScale (reduced-motion aware).
Theme.Motion = {
	Fast = 0.15,
	Normal = 0.3,
	Slow = 0.6,
}
Theme.MotionScale = 1

function Theme.Duration(key: string): number
	return (Theme.Motion[key] or Theme.Motion.Normal) * Theme.MotionScale
end

function Theme.CrosshairColor(name: string): Color3
	if name == "white" then
		return Color3.fromRGB(240, 240, 240)
	elseif name == "green" then
		return Color3.fromRGB(90, 230, 110)
	elseif name == "red" then
		return Color3.fromRGB(240, 80, 70)
	elseif name == "cyan" then
		return Color3.fromRGB(80, 220, 235)
	end
	return Theme.Colors.Accent
end

return Theme
