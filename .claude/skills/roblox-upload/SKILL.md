---
name: roblox-upload
description: 画像（PNG・JPG）・音（MP3・OGG）・3D モデル（GLB・FBX）を Roblox に上げてアセット ID を得る手順。「Roblox に上げて」「アップして」「SE を当てて」「画像を差し替えて」など、手元のファイルをゲームで使うために Roblox のアセットにするときは必ず読む。上げたあとの表（Sounds.luau・Images.luau）への登録までを含む。
---

# Roblox にアセットを上げる

手元のファイルを Open Cloud の Assets API に `curl` で送る。これまでの音・画像・模型はすべてこのやり方で上げてきた。

## 1. 上げる前に（毎回）

- **1つずつ中身を確かめ、ユーザーの許可を取る。** 2026-12-03 に、煙管をくわえた冒険者の絵を上げてアカウントが BAN された。
  - 画像は目で見て確かめる。タバコ・喫煙・酒・薬物・血の多い描写・肌の露出などがないか。怪しいものは一覧にしてユーザーに見せる。
  - 音は、ユーザーが作った・選んだものだけを上げる。
  - 許可は「どのファイルを・どこ（グループ）に」上げるかを示して取る。たくさんあるときは、まず数個で試す。
- **API キーは表示しない・書き残さない。** 環境変数 `ROBLOX_API_KEY`（Windows のユーザー環境変数。Bash でも PowerShell でも読める）を `$ROBLOX_API_KEY` のまま使う。`echo` しない。ファイルやメモに書かない。
- Studio の MCP の `open_cloud_invoke` でも上げられるが、許可したフォルダの外のファイルは拒まれる（`assets/se` は拒まれた）。**ふだんは下の curl を使う。**

## 2. 上げる（Bash）

持ち主は**グループ 377268203**（ゲームのグループ）にする。音はグループの持ち物でないとグループのゲームで鳴らない。画像・模型もそろえてグループに置く。

```bash
cd "C:/Users/shinn/OneDrive/デスクトップ/guild-rpg"
curl -s -X POST https://apis.roblox.com/assets/v1/assets \
  -H "x-api-key: $ROBLOX_API_KEY" \
  --form-string 'request={"assetType":"Audio","displayName":"Number_up","description":"Send Heroes for Loot SFX","creationContext":{"creator":{"groupId":"377268203"}}}' \
  -F "fileContent=@assets/se/Number_up.mp3;type=audio/mpeg"
```

- `request` は `--form-string` で送る（`-F` だと `@` や `;` が解釈される）。
- 種類と `type=` の組み合わせ：

| ファイル | assetType | type= |
| --- | --- | --- |
| .mp3 | Audio | audio/mpeg |
| .ogg | Audio | audio/ogg |
| .png | Image | image/png |
| .jpg | Image | image/jpeg |
| .glb | Model | model/gltf-binary |
| .fbx | Model | model/fbx |

- `displayName` は英数字で、ファイル名か表の鍵にそろえる。日本語や `#` の入ったファイル名は、名前を付けて送る。
- いくつもあるときは `for f in a b c; do ...; done` で回す。

## 3. アセット ID を受け取る

返事は `{"operationId":"…","done":false}`。少し待ってから操作を読む。

```bash
curl -s https://apis.roblox.com/assets/v1/operations/<operationId> -H "x-api-key: $ROBLOX_API_KEY" \
  | grep -o '"done":[a-z]*\|"assetId":"[0-9]*"\|"displayName":"[^"]*"\|"moderationState":"[^"]*"'
```

- `"done":true` と `assetId` が出るまで、数秒おいて読み直す。
- `moderationState` が `Approved` なら使える。`Rejected` ならユーザーに知らせて、その品は使わない。`Reviewing` は時間をおいてもう一度読む。

## 4. ゲームに登録する

| 何 | どこへ | 書き方 |
| --- | --- | --- |
| 効果音 | `src/data/Sounds.luau` の `sounds` | `{ asset = "rbxassetid://<ID>", by = "group 377268203", file = "assets/se/<元のファイル>", volume = 1, gap = 0.1, jitter = 0 }`（項目の意味は表の先頭の説明） |
| 画像 | `src/data/Images.luau`（冒険者のバストアップは `Appearances` の `imageId`） | `"rbxassetid://<ID>"` |
| 声 | `src/data/Tutorial.luau` の `voice` | 言語ごとの ID |
| 模型 | 上げたあと Studio で入れる（`insert_asset`）。Rojo の外なのでプレイスの保存が要る | — |

- 鳴らす・出すコードの側は鍵で引くので、表に足せば反映される。
- `assets/se`・`assets/bgm` の元のファイルはコミットしない（`.gitignore` の外でも入れない）。

## 5. 確かめる

- Studio で Play をやり直して（Play 中の変更は入らない）、実際に鳴る・出ることを確かめる。
- `lune run tools/check` を通す（`tools/balance/History.json` は `git checkout --` で戻す）。
- 上げたファイル・アセット ID・審査の結果を、ユーザーに報告する。
