#!/bin/sh
# オンライン協力の通しの確認: ゲームを人数ぶん同時に起動して自動で遊び、全員が同じ戦闘を見ていたかを比べる。
# 使い方: GODOT=… sh tests/online_play.sh <人数> <戦う回数> [最後の人への追加の指定（quit=1:2 や idle）]
# HOST_EXTRA=quit=1:2 で部屋の主が抜ける場合を確かめる。LIMIT は 1 回の制限時間（秒、既定 150）。
# SLOT_RELAY（中継サーバーの場所）があれば中継越し、なければ直接つなぐ。
GODOT=${GODOT:-godot}
N=${1:-3}; GOAL=${2:-2}; EXTRA=$3
DIR=$(mktemp -d)
PORT=$((48000 + $$ % 1000))
HOW="port=$PORT"
[ -n "$SLOT_RELAY" ] && HOW="relay"
timeout ${LIMIT:-150} $GODOT --headless --path . res://tests/online_play.tscn -- host "$N" "$GOAL" "code=$DIR/code" $HOW $HOST_EXTRA > "$DIR/0.log" 2>&1 &
i=1
while [ $i -lt "$N" ]; do
	X=""; [ $i -eq $((N - 1)) ] && X=$EXTRA
	timeout ${LIMIT:-150} $GODOT --headless --path . res://tests/online_play.tscn -- "$DIR/code" "$N" "$GOAL" $X > "$DIR/$i.log" 2>&1 &
	i=$((i + 1))
done
wait
bad=0
for f in "$DIR"/*.log; do
	grep -E "^(END|WAIT|BACK|QUIT|STUCK)" "$f" || { echo "終わらなかった: $f"; bad=1; }
	if grep -qE "SCRIPT ERROR|Parse Error|STUCK" "$f"; then grep -nE -A2 "SCRIPT ERROR|Parse Error|STUCK" "$f" | head -8; bad=1; fi
	grep -E "^(START|BATTLE|SUM)" "$f" > "$f.sum"
	n=$(wc -l < "$f.sum")
	if ! head -n "$n" "$DIR/0.log.sum" | cmp -s - "$f.sum" && ! head -n "$(wc -l < "$DIR/0.log.sum")" "$f.sum" | cmp -s - "$DIR/0.log.sum"; then
		echo "食い違い: $f"; diff "$DIR/0.log.sum" "$f.sum" | head -5; bad=1
	fi
done
echo "ターンの合計を $(grep -c SUM "$DIR/0.log.sum") 個比べた（記録: $DIR）"
[ $bad -eq 0 ] && echo "online_play: OK" || { echo "online_play: NG"; exit 1; }
