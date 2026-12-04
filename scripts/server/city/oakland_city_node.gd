class_name OaklandCityNode
extends CitySimulationNode
## Dedicated Oakland city simulation node inside an official shard (shard_01 or shard_02).

const CITY_ID := "oakland"


func _init(
	shard_id: String,
	listen_host: String,
	listen_port: int,
	gateway_host: String,
	gateway_port: int,
	internal_secret: String = "",
	node_instance_id: String = "",
	heartbeat_interval_sec: int = 5
) -> void:
	super(
		CITY_ID,
		shard_id,
		listen_host,
		listen_port,
		gateway_host,
		gateway_port,
		internal_secret,
		node_instance_id,
		heartbeat_interval_sec
	)
