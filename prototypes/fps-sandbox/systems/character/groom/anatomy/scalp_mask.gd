extends RefCounted
## Provisional, deliberately conservative hairline authored in canonical HM08
## rest space. Azimuth 0 = front, 180 = nape; linear surface interpolation.
## Human review is required before approving this anatomical mask.
const CENTER_Z: float = 0.045
const ANGLES: Array[float] = [0,15,30,45,60,75,90,105,120,135,150,165,180]
const HEIGHTS: Array[float] = [1.608,1.609,1.612,1.609,1.590,1.574,1.568,1.565,1.551,1.530,1.514,1.510,1.510]

static func signed_margin(point: Vector3) -> float:
	var angle: float=rad_to_deg(atan2(absf(point.x),point.z-CENTER_Z))
	var index: int=clampi(floori(angle/15.0),0,ANGLES.size()-2)
	var fraction: float=clampf((angle-ANGLES[index])/15.0,0.0,1.0)
	var boundary: float=lerpf(HEIGHTS[index],HEIGHTS[index+1],smoothstep(0.0,1.0,fraction))
	return minf(point.y-boundary,0.075-absf(point.x))
