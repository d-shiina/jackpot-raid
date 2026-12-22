class_name RngService
extends RefCounted
## 乱数の管理。ゲーム進行用と演出用を別の系列にして、
## 演出の有無や回数がゲーム結果に影響しないようにする。

var seed_value: int
var game: RandomNumberGenerator = RandomNumberGenerator.new()
var fx: RandomNumberGenerator = RandomNumberGenerator.new()
## 告知演出の抽選用。内部抽選（game）と分けて、告知の設定や回数がゲーム結果に影響しないようにする。
var announce: RandomNumberGenerator = RandomNumberGenerator.new()

## ゲーム効果（時間干渉・運命逆転）の抽選用。結果に効くが、内部抽選（game）の系列をずらさないために分ける。
var effect: RandomNumberGenerator = RandomNumberGenerator.new()

## 敵の行動の選択に使う種。スロットの抽選とは別の系列。
var enemy: RandomNumberGenerator = RandomNumberGenerator.new()


func _init(p_seed: int = 0) -> void:
	reseed(p_seed if p_seed != 0 else int(Time.get_unix_time_from_system() * 1000.0))


func reseed(p_seed: int) -> void:
	seed_value = p_seed
	game.seed = p_seed
	game.state = hash(p_seed)
	fx.seed = hash([p_seed, "fx"])
	announce.seed = hash([p_seed, "announce"])
	effect.seed = hash([p_seed, "effect"])
	enemy.seed = hash([p_seed, "enemy"])
