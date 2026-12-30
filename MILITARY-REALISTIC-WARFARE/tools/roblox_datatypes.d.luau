-- Hand-written declarations for Roblox data types and globals that are not
-- part of the reflection API dump. Consumed by tools/gen_roblox_types.py.
declare class EnumItem
	Name: string
	Value: number
	EnumType: {[string]: any}
end

declare class Vector3
	X: number
	Y: number
	Z: number
	Magnitude: number
	Unit: Vector3
	function Angle(self, other: Vector3): number
	function Cross(self, other: Vector3): Vector3
	function Dot(self, other: Vector3): number
	function FuzzyEq(self, other: Vector3, epsilon: number?): boolean
	function Lerp(self, other: Vector3, alpha: number): Vector3
	function Max(self, other: Vector3): Vector3
	function Min(self, other: Vector3): Vector3
	function Abs(self): Vector3
end
declare Vector3: {
	new: ((x: number, y: number, z: number) -> Vector3) & ((x: number?, y: number?) -> Vector3) & (() -> Vector3),
	zero: Vector3,
	one: Vector3,
	xAxis: Vector3,
	yAxis: Vector3,
	zAxis: Vector3,
	max: (a: Vector3, b: Vector3) -> Vector3,
	min: (a: Vector3, b: Vector3) -> Vector3,
	abs: (v: Vector3) -> Vector3,
}

declare class Vector2
	X: number
	Y: number
	Magnitude: number
	Unit: Vector2
	function Cross(self, other: Vector2): number
	function Dot(self, other: Vector2): number
	function Lerp(self, other: Vector2, alpha: number): Vector2
	function FuzzyEq(self, other: Vector2, epsilon: number?): boolean
	function Max(self, other: Vector2): Vector2
	function Min(self, other: Vector2): Vector2
	function Abs(self): Vector2
end
declare Vector2: {
	new: ((x: number, y: number) -> Vector2) & ((x: number?, y: number?) -> Vector2) & (() -> Vector2),
	zero: Vector2,
	one: Vector2,
}

declare class Vector3int16
	X: number
	Y: number
	Z: number
end
declare Vector3int16: { new: (x: number, y: number, z: number) -> Vector3int16 }

declare class Vector2int16
	X: number
	Y: number
end
declare Vector2int16: { new: (x: number, y: number) -> Vector2int16 }

declare class CFrame
	X: number
	Y: number
	Z: number
	Position: Vector3
	Rotation: CFrame
	LookVector: Vector3
	RightVector: Vector3
	UpVector: Vector3
	XVector: Vector3
	YVector: Vector3
	ZVector: Vector3
	R00: number
	R01: number
	R02: number
	R10: number
	R11: number
	R12: number
	R20: number
	R21: number
	R22: number
	function GetComponents(self): (number, number, number, number, number, number, number, number, number, number, number, number)
	function Inverse(self): CFrame
	function Lerp(self, other: CFrame, alpha: number): CFrame
	function FuzzyEq(self, other: CFrame, epsilon: number): boolean
	function PointToWorldSpace(self, point: Vector3): Vector3
	function PointToObjectSpace(self, point: Vector3): Vector3
	function VectorToWorldSpace(self, vec: Vector3): Vector3
	function VectorToObjectSpace(self, vec: Vector3): Vector3
	function ToWorldSpace(self, other: CFrame): CFrame
	function ToObjectSpace(self, other: CFrame): CFrame
	function ToAxisAngle(self): (Vector3, number)
	function ToOrientation(self): (number, number, number)
	function ToEulerAnglesXYZ(self): (number, number, number)
	function ToEulerAnglesYXZ(self): (number, number, number)
	function Orthonormalize(self): CFrame
	function AxisToOrientation(self, axis: Vector3): CFrame
end
declare CFrame: {
	new: ((x: number?, y: number?, z: number?, R00: number?, R01: number?, R02: number?, R10: number?, R11: number?, R12: number?, R20: number?, R21: number?, R22: number?) -> CFrame) & ((pos: Vector3) -> CFrame) & ((pos: Vector3, lookAt: Vector3) -> CFrame),
	identity: CFrame,
	Angles: (rx: number, ry: number, rz: number) -> CFrame,
	fromEulerAnglesXYZ: (rx: number, ry: number, rz: number) -> CFrame,
	fromEulerAnglesYXZ: (rx: number, ry: number, rz: number) -> CFrame,
	fromOrientation: (rx: number, ry: number, rz: number) -> CFrame,
	fromAxisAngle: (axis: Vector3, angle: number) -> CFrame,
	lookAt: (at: Vector3, lookAt: Vector3, up: Vector3?) -> CFrame,
	fromMatrix: (pos: Vector3, vX: Vector3?, vY: Vector3?, vZ: Vector3?) -> CFrame,
}

declare class Color3
	R: number
	G: number
	B: number
	function Lerp(self, other: Color3, alpha: number): Color3
	function ToHSV(self): (number, number, number)
end
declare Color3: {
	new: ((r: number, g: number, b: number) -> Color3) & ((r: number?, g: number?) -> Color3) & (() -> Color3),
	fromRGB: (r: number, g: number, b: number) -> Color3,
	fromHSV: (h: number, s: number, v: number) -> Color3,
	fromHex: (hex: string) -> Color3,
}

declare class UDim
	Scale: number
	Offset: number
end
declare UDim: { new: (scale: number, offset: number) -> UDim }

declare class UDim2
	X: UDim
	Y: UDim
	Width: UDim
	Height: UDim
end
declare UDim2: {
	new: ((xScale: number, xOffset: number, yScale: number, yOffset: number) -> UDim2) & ((x: UDim, y: UDim) -> UDim2),
	fromScale: (xScale: number, yScale: number) -> UDim2,
	fromOffset: (xOffset: number, yOffset: number) -> UDim2,
}

declare class Rect
	Min: Vector2
	Max: Vector2
	Width: number
	Height: number
end
declare Rect: {
	new: ((min: Vector2, max: Vector2) -> Rect) & ((minX: number, minY: number, maxX: number, maxY: number) -> Rect),
}

declare class Ray
	Origin: Vector3
	Direction: Vector3
	Unit: Ray
	function ClosestPoint(self, point: Vector3): Vector3
	function Distance(self, point: Vector3): number
end
declare Ray: { new: (origin: Vector3, direction: Vector3) -> Ray }

declare class Region3
	Min: Vector3
	Max: Vector3
	CFrame: CFrame
	Size: Vector3
	function ExpandToGrid(self, resolution: number): ()
end
declare Region3: { new: (min: Vector3, max: Vector3) -> Region3, fromRegion: (...any) -> Region3 }

declare class TweenInfo
	Time: number
	EasingStyle: EnumItem
	EasingDirection: EnumItem
	RepeatCount: number
	Reverses: boolean
	DelayTime: number
end
declare TweenInfo: {
	new: (time: number?, easingStyle: EnumItem?, easingDirection: EnumItem?, repeatCount: number?, reverses: boolean?, delayTime: number?) -> TweenInfo,
}

declare class NumberSequenceKeypoint
	Time: number
	Value: number
	Envelope: number
end
declare NumberSequenceKeypoint: { new: (time: number, value: number, envelope: number?) -> NumberSequenceKeypoint }

declare class NumberSequence
	Keypoints: {NumberSequenceKeypoint}
end
declare NumberSequence: {
	new: ((n: number) -> NumberSequence) & ((kp0: NumberSequenceKeypoint, kp1: NumberSequenceKeypoint) -> NumberSequence) & ((...any) -> NumberSequence),
}

declare class ColorSequenceKeypoint
	Time: number
	Value: Color3
end
declare ColorSequenceKeypoint: { new: (time: number, color: Color3) -> ColorSequenceKeypoint }

declare class ColorSequence
	Keypoints: {ColorSequenceKeypoint}
end
declare ColorSequence: {
	new: ((c: Color3) -> ColorSequence) & ((c0: Color3, c1: Color3) -> ColorSequence) & ((...any) -> ColorSequence),
}

declare class NumberRange
	Min: number
	Max: number
end
declare NumberRange: { new: (min: number, max: number) -> NumberRange }

declare class PhysicalProperties
	Density: number
	Friction: number
	Elasticity: number
	FrictionWeight: number
	ElasticityWeight: number
end
declare PhysicalProperties: {
	new: ((density: number, friction: number, elasticity: number, frictionWeight: number, elasticityWeight: number) -> PhysicalProperties) & ((material: EnumItem) -> PhysicalProperties),
}

declare class BrickColor
	Name: string
	Number: number
	Color: Color3
	r: number
	g: number
	b: number
end
declare BrickColor: {
	new: ((value: number) -> BrickColor) & ((name: string) -> BrickColor) & ((color: Color3) -> BrickColor),
	Red: BrickColor,
	Gray: BrickColor,
	White: BrickColor,
	Black: BrickColor,
	Blue: BrickColor,
	DarkGray: BrickColor,
	Yellow: BrickColor,
	Green: BrickColor,
	palette: (value: number) -> BrickColor,
	Random: () -> BrickColor,
}

declare class Axes
	X: boolean
	Y: boolean
	Z: boolean
end
declare Axes: { new: ((x: boolean?, y: boolean?, z: boolean?) -> Axes) & ((axis: EnumItem) -> Axes) & (() -> Axes) }

declare class Faces
	Top: boolean
	Bottom: boolean
	Left: boolean
	Right: boolean
	Back: boolean
	Front: boolean
end
declare Faces: { new: (...EnumItem) -> Faces }

declare class RaycastParams
	FilterDescendantsInstances: {Instance}
	FilterType: EnumItem
	IgnoreWater: boolean
	BruteForceAllSlow: boolean
	CollisionGroup: string
	RespectCanCollide: boolean
end
declare RaycastParams: { new: () -> RaycastParams }

declare class RaycastResult
	Distance: number
	Instance: Instance
	Material: EnumItem
	Normal: Vector3
	Position: Vector3
end

declare class OverlapParams
	FilterDescendantsInstances: {Instance}
	FilterType: EnumItem
	MaxParts: number
	CollisionGroup: string
	BruteForceAllSlow: boolean
	RespectCanCollide: boolean
end
declare OverlapParams: { new: () -> OverlapParams }

declare class DateTime
	UnixTimestamp: number
	UnixTimestampMillis: number
	Year: number
	Month: number
	Day: number
	Hour: number
	Minute: number
	Second: number
	Millisecond: number
	function ToIsoDate(self): string
	function FormatUniversalTime(self,format: string,locale: string?): string
	function ToLocalTime(self): DateTime
	function ToUniversalTime(self): DateTime
end
declare DateTime: {
	new: (unixTimestamp: number?) -> DateTime,
	now: () -> DateTime,
	fromUnixTimestamp: (timestamp: number) -> DateTime,
	fromUnixTimestampMillis: (timestamp: number) -> DateTime,
	fromUniversalTime: (year: number?, month: number?, day: number?, hour: number?, minute: number?, second: number?, millisecond: number?) -> DateTime,
	fromLocalTime: (year: number?, month: number?, day: number?, hour: number?, minute: number?, second: number?, millisecond: number?) -> DateTime,
	fromIsoDate: (isoDate: string) -> DateTime,
}

declare class FontFace
	Family: string
	Weight: EnumItem
	Style: EnumItem
end
declare FontFace: { new: (family: string, weight: EnumItem?, style: EnumItem?) -> FontFace }

declare class Random
	function NextInteger(self, min: number, max: number): number
	function NextNumber(self, min: number?, max: number?): number
	function NextUnitVector(self): Vector3
	function Clone(self): Random
	function Shuffle(self, t: {any}): ()
end
declare Random: { new: (seed: number?) -> Random }

declare TeleportOptions: { new: () -> TeleportOptions }

declare function warn(...: any)
declare function print(...: any)
declare function printwarn(...: any)
declare function UserSettings(): UserSettings
declare function identityOrDefault<T>(value: T?, default: T): T

declare game: DataModel
declare Game: DataModel
declare workspace: Workspace
declare Workspace: Workspace
declare shared: { [any]: any }
declare plugin: Plugin
declare script: any
