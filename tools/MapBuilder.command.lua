-- MRW ISLAND BLOCKOUT v0.1
-- Run in Studio > View > Command Bar, in Edit mode (not Play).
-- Creates only Workspace.MRW_Island. Does not clear or alter existing map assets.
local W = game:GetService("Workspace")
if W:FindFirstChild("MRW_Island") then
    warn("[MRW] MRW_Island already exists; nothing changed.")
    return
end
local root = Instance.new("Folder")
root.Name = "MRW_Island"
root.Parent = W
local function folder(name)
    local f = Instance.new("Folder")
    f.Name = name
    f.Parent = root
    return f
end
local ground, roads, districts, nature, markers =
    folder("01_Ground"), folder("02_Roads"), folder("03_Districts"),
    folder("04_Nature"), folder("05_Landmarks")
local colors = {
    grass = Color3.fromRGB(91,119,75), sand = Color3.fromRGB(190,173,125),
    road = Color3.fromRGB(55,59,62), concrete = Color3.fromRGB(125,129,128),
    wall = Color3.fromRGB(157,153,137), roof = Color3.fromRGB(74,79,82),
    blue = Color3.fromRGB(73,112,139), water = Color3.fromRGB(43,105,128),
    tree = Color3.fromRGB(64,103,62), trunk = Color3.fromRGB(102,76,52),
    line = Color3.fromRGB(220,210,170)
}
local function makePart(parent, name, size, cf, color, material, transparency)
    local p = Instance.new("Part")
    p.Name, p.Size, p.CFrame = name, size, cf
    p.Anchored = true
    p.TopSurface, p.BottomSurface = Enum.SurfaceType.Smooth, Enum.SurfaceType.Smooth
    p.Color, p.Material = color or colors.concrete, material or Enum.Material.Concrete
    p.Transparency = transparency or 0
    p.Parent = parent
    return p
end
local function block(parent,name,x,y,z,sx,sy,sz,color,material)
    return makePart(parent,name,Vector3.new(sx,sy,sz),CFrame.new(x,y,z),color,material)
end
-- Flat prototype island and surrounding ocean. Terrain is deliberately untouched.
block(ground,"Ocean",0,-20,0,3000,2,3000,colors.water,Enum.Material.SmoothPlastic)
block(ground,"Island_Base",0,-7,0,1900,22,1900,colors.grass,Enum.Material.Ground)
block(ground,"Shore_North",0,4.2,-941,1900,1,18,colors.sand,Enum.Material.Sand)
block(ground,"Shore_South",0,4.2,941,1900,1,18,colors.sand,Enum.Material.Sand)
block(ground,"Shore_East",941,4.2,0,18,1,1900,colors.sand,Enum.Material.Sand)
block(ground,"Shore_West",-941,4.2,0,18,1,1900,colors.sand,Enum.Material.Sand)
local function road(name,x,z,sx,sz)
    block(roads,name,x,4.55,z,sx,0.8,sz,colors.road,Enum.Material.Asphalt)
end
road("Ring_North",0,-390,1050,42)
road("Ring_South",0,390,1050,42)
road("Ring_East",390,0,42,1050)
road("Ring_West",-390,0,42,1050)
road("Main_North_South",0,0,38,760)
road("Main_East_West",0,0,760,38)
road("Airfield_Connector",0,-610,34,470)
road("Port_Connector",610,80,34,500)
road("Industrial_Connector",0,610,34,470)
road("Forest_Connector",-610,0,34,500)
local function district(name,x,z,tint)
    local m = Instance.new("Model")
    m.Name, m.Parent = name, districts
    local pad = block(m,"District_Ground",x,4.25,z,300,0.35,300,tint,Enum.Material.Ground)
    pad.Transparency = 0.18
    return m
end
local function building(parent,name,x,z,sx,sz,h,wall,roof)
    local m = Instance.new("Model")
    m.Name, m.Parent = name, parent
    local y, t = 5, 3
    block(m,"Foundation",x,y+1,z,sx,2,sz,colors.concrete)
    block(m,"North_Wall",x,y+h/2,z-sz/2+t/2,sx,h,t,wall)
    block(m,"South_Wall",x,y+h/2,z+sz/2-t/2,sx,h,t,wall)
    block(m,"West_Wall",x-sx/2+t/2,y+h/2,z,t,h,sz-2*t,wall)
    block(m,"East_Wall",x+sx/2-t/2,y+h/2,z,t,h,sz-2*t,wall)
    block(m,"Roof",x,y+h+1,z,sx+2,2,sz+2,roof or colors.roof,Enum.Material.Metal)
    return m
end
local town = district("Central_Town",0,0,Color3.fromRGB(125,119,99))
building(town,"Town_Hall",-115,-105,86,66,34,colors.wall)
building(town,"Apartment_A",105,-120,58,54,48,colors.blue)
building(town,"Apartment_B",120,105,62,58,42,colors.wall)
building(town,"Market_Hall",-115,115,90,60,24,colors.wall)
building(town,"House_A",-220,15,48,42,18,colors.wall)
building(town,"House_B",220,-10,48,42,18,colors.wall)
local air = district("North_Airfield",0,-690,Color3.fromRGB(117,120,105))
road("Runway",0,-735,650,72)
road("Taxiway",0,-590,380,34)
building(air,"Terminal",-205,-650,105,70,28,colors.wall)
building(air,"Hangar_A",185,-735,120,90,30,colors.concrete)
building(air,"Hangar_B",185,-570,100,76,26,colors.concrete)
for i=-2,2 do block(air,"Runway_Marking_"..(i+3),i*95,5.1,-735,5,0.15,48,colors.line,Enum.Material.SmoothPlastic) end
local port = district("East_Port",690,80,Color3.fromRGB(125,125,112))
block(port,"Dock",710,5,0,250,3,190,colors.concrete)
building(port,"Warehouse_A",620,-95,100,72,24,colors.concrete)
building(port,"Warehouse_B",790,150,110,80,26,colors.wall)
for i=1,5 do
    block(port,"Container_"..i,570+i*35,15,100,28,20,62,
        i%2==0 and colors.blue or Color3.fromRGB(151,103,72),Enum.Material.Metal)
end
local industrial = district("South_Industrial",0,690,Color3.fromRGB(119,116,103))
building(industrial,"Factory_Main",-100,690,140,100,34,colors.concrete)
building(industrial,"Substation",125,590,72,64,22,colors.wall)
building(industrial,"Storage_Shed",145,790,84,58,20,colors.concrete)
local forest = district("West_Forest",-690,0,Color3.fromRGB(75,111,67))
for i=1,34 do
    local a=i/34*math.pi*2
    local r=115+(i*37%105)
    local x,z=-690+math.cos(a)*r,math.sin(a)*r
    local h=18+(i%5)*3
    block(nature,"Tree_Trunk_"..i,x,5+h/2,z,5,h,5,colors.trunk,Enum.Material.Wood)
    local crown=makePart(nature,"Tree_Crown_"..i,Vector3.new(24,24,24),CFrame.new(x,5+h+7,z),colors.tree,Enum.Material.Grass)
    crown.Shape=Enum.PartType.Ball
end
building(forest,"Ranger_Station",-690,-30,58,48,18,colors.wall)
local campus = district("SouthEast_Campus",650,650,Color3.fromRGB(120,124,113))
building(campus,"Research_Main",610,610,115,82,32,colors.blue)
building(campus,"Research_Annex",760,730,72,60,22,colors.wall)
building(campus,"Visitor_Center",770,555,60,48,18,colors.wall)
for i,v in ipairs({{-720,-690,150,55,130},{-760,690,180,65,160},{700,-650,170,48,140},{360,760,125,38,115}}) do
    local hill=makePart(nature,"Hill_"..i,Vector3.new(v[3],v[4],v[5]),CFrame.new(v[1],5+v[4]/2,v[2]),colors.grass,Enum.Material.Grass)
    hill.Shape=Enum.PartType.Ball
end
local function marker(name,x,z,desc)
    local p=makePart(markers,name,Vector3.new(22,1,22),CFrame.new(x,6,z),Color3.fromRGB(255,196,75),Enum.Material.Neon,0.25)
    p.CanCollide=false
    p:SetAttribute("Description",desc)
    local gui=Instance.new("BillboardGui")
    gui.Name,gui.Size,gui.StudsOffset,gui.AlwaysOnTop="Label",UDim2.fromOffset(190,42),Vector3.new(0,18,0),true
    gui.Parent=p
    local label=Instance.new("TextLabel")
    label.Size, label.BackgroundTransparency=UDim2.fromScale(1,1),1
    label.Text, label.TextColor3=name:gsub("_"," "),Color3.new(1,1,1)
    label.TextStrokeTransparency,label.TextScaled,label.Font=0.25,true,Enum.Font.GothamBold
    label.Parent=gui
end
marker("CENTRAL_TOWN",0,0,"Main urban district")
marker("NORTH_AIRFIELD",0,-690,"Airfield landmark")
marker("EAST_PORT",690,80,"Coastal district")
marker("SOUTH_INDUSTRIAL",0,690,"Factory district")
marker("WEST_FOREST",-690,0,"Woodland district")
marker("SOUTHEAST_CAMPUS",650,650,"Research campus")
for i,pos in ipairs({Vector3.new(-35,6,-35),Vector3.new(35,6,-35),Vector3.new(-35,6,35),Vector3.new(35,6,35)}) do
    local p=makePart(markers,"Test_Spawn_"..i,Vector3.new(12,1,12),CFrame.new(pos),Color3.fromRGB(82,190,130),Enum.Material.Neon,0.35)
    p.CanCollide=false
end
print("[MRW MapBuilder] Island blockout created. Review scale and performance before detailing.")
