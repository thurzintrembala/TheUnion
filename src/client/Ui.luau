--!strict
-- Pequenos construtores de UI usados pelo menu de inventário, HUD e miras.
-- Tudo com instâncias simples (Frame, TextLabel, UIStroke), sem imagens externas.

local Ui = {}

Ui.Colors = {
	Accent = Color3.fromRGB(255, 122, 32), -- laranja de destaque
	Text = Color3.fromRGB(236, 236, 232),
	Muted = Color3.fromRGB(150, 152, 156),
	Panel = Color3.fromRGB(16, 18, 22),
	PanelLight = Color3.fromRGB(34, 38, 44),
	Shield = Color3.fromRGB(110, 200, 255),
	Health = Color3.fromRGB(226, 60, 52),
	Crit = Color3.fromRGB(255, 206, 64),
}

Ui.Font = Enum.Font.GothamMedium
Ui.FontBold = Enum.Font.GothamBold

export type Props = { [string]: any }

-- string.upper não converte letras acentuadas; esta versão converte.
local ACCENTS: { [string]: string } = {
	["á"] = "Á",
	["à"] = "À",
	["â"] = "Â",
	["ã"] = "Ã",
	["é"] = "É",
	["ê"] = "Ê",
	["í"] = "Í",
	["ó"] = "Ó",
	["ô"] = "Ô",
	["õ"] = "Õ",
	["ú"] = "Ú",
	["ç"] = "Ç",
}
function Ui.upper(text: string): string
	local result = string.upper(text)
	for lower, upper in ACCENTS do
		result = string.gsub(result, lower, upper)
	end
	return result
end

function Ui.new(className: string, props: Props, children: { Instance }?): any
	local instance = Instance.new(className)
	local parent = props.Parent
	for key, value in props do
		if key ~= "Parent" then
			(instance :: any)[key] = value
		end
	end
	if children then
		for _, child in children do
			child.Parent = instance
		end
	end
	if parent then
		instance.Parent = parent
	end
	return instance
end

function Ui.frame(props: Props): Frame
	local defaults: Props = {
		BorderSizePixel = 0,
		BackgroundColor3 = Ui.Colors.Panel,
	}
	for key, value in props do
		defaults[key] = value
	end
	return Ui.new("Frame", defaults)
end

function Ui.label(props: Props): TextLabel
	local defaults: Props = {
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		Font = Ui.Font,
		TextColor3 = Ui.Colors.Text,
		TextSize = 16,
		TextXAlignment = Enum.TextXAlignment.Left,
	}
	for key, value in props do
		defaults[key] = value
	end
	return Ui.new("TextLabel", defaults)
end

function Ui.button(props: Props): TextButton
	local defaults: Props = {
		BorderSizePixel = 0,
		AutoButtonColor = true,
		BackgroundColor3 = Ui.Colors.PanelLight,
		Font = Ui.Font,
		TextColor3 = Ui.Colors.Text,
		TextSize = 16,
		Text = "",
	}
	for key, value in props do
		defaults[key] = value
	end
	return Ui.new("TextButton", defaults)
end

function Ui.stroke(parent: Instance, color: Color3, thickness: number?, transparency: number?): UIStroke
	return Ui.new("UIStroke", {
		Color = color,
		Thickness = thickness or 1,
		Transparency = transparency or 0,
		ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
		Parent = parent,
	})
end

function Ui.padding(parent: Instance, pixels: number): UIPadding
	local p = UDim.new(0, pixels)
	return Ui.new("UIPadding", {
		PaddingTop = p,
		PaddingBottom = p,
		PaddingLeft = p,
		PaddingRight = p,
		Parent = parent,
	})
end

function Ui.list(parent: Instance, spacing: number, horizontal: boolean?): UIListLayout
	return Ui.new("UIListLayout", {
		Padding = UDim.new(0, spacing),
		FillDirection = if horizontal then Enum.FillDirection.Horizontal else Enum.FillDirection.Vertical,
		SortOrder = Enum.SortOrder.LayoutOrder,
		Parent = parent,
	})
end

return Ui
