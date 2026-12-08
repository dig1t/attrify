--!strict
--[[
	@class Billboard
	Adds a BillboardGui with text above a part.

	Attributes:
	- attr_text: string (default: "") - Text to display
	- attr_text_color: Color3 (default: white) - Text color
	- attr_text_size: number (default: 24) - Text height in phone px seen from
	  REFERENCE studs away, in a box 200 x 50 px there; the billboard is sized
	  in studs, so the text shrinks with distance and stops growing nearer
	  than NEAR studs
	- attr_offset: number (default: 3) - Offset above the part
	- attr_font: Font (default: Gotham Bold) - Text font
]]

local RunService = game:GetService("RunService")

local Attrify = script.Parent.Parent.Parent

local CollectionWatcher = require(Attrify.Modules.CollectionWatcher)

local COLLECTION_TAG = "billboard"
local IS_CLIENT = RunService:IsClient()
local DEFAULT_TEXT = ""
local DEFAULT_TEXT_COLOR = Color3.new(1, 1, 1)
local DEFAULT_TEXT_SIZE = 24
local DEFAULT_OFFSET = 3
local DEFAULT_FONT = Enum.Font.GothamBold
-- Phone px size of the billboard at REFERENCE studs from the camera
local WIDTH_PX = 200
local HEIGHT_PX = 50
local REFERENCE = 30
-- Studs from the camera inside which the billboard stops growing
local NEAR = 14
-- Size share changes smaller than this are not written
local SHARE_STEP = 0.005

local BillboardWatcher: CollectionWatcher.CollectionWatcher<BasePart> =
	CollectionWatcher.new(COLLECTION_TAG)

--[[
	Studs that cover `px` px on a 389 px tall phone viewport seen from
	`distance` studs with the default 70 degree field of view.
]]
local function studs(px: number, distance: number): number
	return px * distance * 2 * math.tan(math.rad(35)) / 389
end

--[[
	The text's height as a share of the billboard's, from attr_text_size in px.
]]
local function textShare(textSize: number): number
	return math.clamp(textSize / HEIGHT_PX, 0, 1)
end

--[[
	The world point the billboard is drawn at: its Adornee or Parent plus
	StudsOffsetWorldSpace.
]]
local function anchorOf(gui: BillboardGui): Vector3?
	local adornee = gui.Adornee or gui.Parent
	if not adornee or not adornee:IsDescendantOf(workspace) then
		return nil
	end
	local at: Vector3
	if adornee:IsA("BasePart") then
		at = adornee.Position
	elseif adornee:IsA("Attachment") then
		at = adornee.WorldPosition
	elseif adornee:IsA("Model") then
		at = adornee:GetPivot().Position
	else
		return nil
	end
	return at + gui.StudsOffsetWorldSpace
end

--[[
	Keeps a stud-sized billboard from looking bigger than it does from `near`
	studs away: TextScaled ignores a UITextSizeConstraint there, so the Size
	itself shrinks with the camera distance each frame. A Size written by
	anything else becomes the new full size. Client only; the returned
	connection stops it.
]]
local function holdNear(gui: BillboardGui, near: number): RBXScriptConnection
	local base = gui.Size
	local applied = gui.Size
	local current = 1
	local connection: RBXScriptConnection
	connection = RunService.RenderStepped:Connect(function()
		if not gui.Parent then
			connection:Disconnect()
			return
		end
		if gui.Size ~= applied then
			base = gui.Size
			applied = gui.Size
			current = 1
		end
		local camera = workspace.CurrentCamera
		local at = if gui.Enabled and camera then anchorOf(gui) else nil
		if not at or not camera then
			return
		end
		local share = math.clamp((at - camera.CFrame.Position).Magnitude / near, 0, 1)
		if
			share ~= current and (share == 1 or math.abs(share - current) > SHARE_STEP)
		then
			current = share
			gui.Size = UDim2.fromScale(base.X.Scale * share, base.Y.Scale * share)
			-- Read back: Size is stored as float32, so the written value can differ
			applied = gui.Size
		end
	end)
	return connection
end

--[[
	Applies attr_font when it holds a Font, else the default font.
]]
local function applyFont(textLabel: TextLabel, part: BasePart)
	local font = part:GetAttribute("attr_font")

	if typeof(font) == "Font" then
		textLabel.FontFace = font
	else
		textLabel.Font = DEFAULT_FONT
	end
end

BillboardWatcher:RegisterHandler(
	function(object: CollectionWatcher.CollectionObject<BasePart>)
		if not IS_CLIENT then
			return
		end

		local text = object.context:GetAttribute("attr_text") :: string? or DEFAULT_TEXT
		local textColor = object.context:GetAttribute("attr_text_color") :: Color3?
			or DEFAULT_TEXT_COLOR
		local textSize = object.context:GetAttribute("attr_text_size") :: number?
			or DEFAULT_TEXT_SIZE
		local offset = object.context:GetAttribute("attr_offset") :: number?
			or DEFAULT_OFFSET

		local billboard = Instance.new("BillboardGui")
		billboard.ResetOnSpawn = false
		billboard.Size =
			UDim2.fromScale(studs(WIDTH_PX, REFERENCE), studs(HEIGHT_PX, REFERENCE))
		billboard.StudsOffset = Vector3.new(0, offset, 0)
		billboard.AlwaysOnTop = true
		billboard.Parent = object.context

		local textLabel = Instance.new("TextLabel")
		textLabel.AnchorPoint = Vector2.new(0.5, 0.5)
		textLabel.Position = UDim2.fromScale(0.5, 0.5)
		textLabel.Size = UDim2.fromScale(1, textShare(textSize))
		textLabel.BackgroundTransparency = 1
		textLabel.Text = text
		textLabel.TextColor3 = textColor
		applyFont(textLabel, object.context)
		textLabel.TextScaled = true
		textLabel.Parent = billboard

		local hold = holdNear(billboard, NEAR)

		local attributeConnection = object.context.AttributeChanged:Connect(
			function(attributeName)
				if attributeName == "attr_text" then
					textLabel.Text = object.context:GetAttribute(
							"attr_text"
						) :: string? or DEFAULT_TEXT
				elseif attributeName == "attr_text_color" then
					textLabel.TextColor3 = object.context:GetAttribute(
							"attr_text_color"
						) :: Color3? or DEFAULT_TEXT_COLOR
				elseif attributeName == "attr_text_size" then
					textLabel.Size = UDim2.fromScale(
						1,
						textShare(
							object.context:GetAttribute("attr_text_size") :: number?
								or DEFAULT_TEXT_SIZE
						)
					)
				elseif attributeName == "attr_font" then
					applyFont(textLabel, object.context)
				elseif attributeName == "attr_offset" then
					billboard.StudsOffset = Vector3.new(
						0,
						object.context:GetAttribute("attr_offset") :: number?
							or DEFAULT_OFFSET,
						0
					)
				end
			end
		)

		object.Destroyed:Once(function()
			attributeConnection:Disconnect()
			hold:Disconnect()
			billboard:Destroy()
		end)
	end
)

return BillboardWatcher
