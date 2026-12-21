#!/usr/bin/env bash
# 유저스크립트 배포: 변경된 *.user.js 를 커밋하고 origin 으로 push 한다.
#
# 사용법:
#   ./deploy.sh                     변경된 *.user.js 전부 배포
#   ./deploy.sh RememberThis.user.js  지정한 파일만 배포
#   ./deploy.sh -m "메시지" [파일...]  커밋 메시지 직접 지정
#   ./deploy.sh -n [파일...]        dry-run (커밋/푸시 없이 대상만 표시)
set -euo pipefail

cd "$(dirname "${BASH_SOURCE[0]}")"

msg=""
dry=0
while getopts ":m:nh" opt; do
  case $opt in
    m) msg=$OPTARG ;;
    n) dry=1 ;;
    h) sed -n '2,8p' "$0" | sed 's/^# \{0,1\}//'; exit 0 ;;
    :) echo "옵션 -$OPTARG 에 값이 필요합니다." >&2; exit 2 ;;
    *) echo "알 수 없는 옵션: -$OPTARG" >&2; exit 2 ;;
  esac
done
shift $((OPTIND - 1))

branch=$(git rev-parse --abbrev-ref HEAD)

# 대상 파일 결정
files=()
if [ $# -gt 0 ]; then
  for f in "$@"; do
    [ -f "$f" ] || { echo "파일 없음: $f" >&2; exit 1; }
    files+=("$f")
  done
else
  while IFS= read -r -d '' f; do
    files+=("$f")
  done < <(git ls-files -m -o --exclude-standard -z -- '*.user.js')
fi

if [ ${#files[@]} -eq 0 ]; then
  echo "배포할 변경된 *.user.js 가 없습니다."
  exit 0
fi

# 대상별 @version 추출 및 변경 여부 확인
declare -a labels=()
for f in "${files[@]}"; do
  ver=$(sed -n 's|^//[[:space:]]*@version[[:space:]]\+||p' "$f" | head -n1 | tr -d '\r')
  [ -n "$ver" ] || { echo "경고: $f 에 @version 이 없습니다." >&2; ver="?"; }

  # 이전 커밋과 버전이 같으면 올리는 걸 잊었을 가능성이 있으므로 경고
  if git cat-file -e "HEAD:$f" 2>/dev/null; then
    old=$(git show "HEAD:$f" | sed -n 's|^//[[:space:]]*@version[[:space:]]\+||p' | head -n1 | tr -d '\r')
    if [ "$old" = "$ver" ]; then
      echo "경고: $f 의 @version($ver)이 마지막 커밋과 같습니다." >&2
    fi
  fi
  labels+=("$f ($ver)")
done

echo "브랜치: $branch"
echo "배포 대상:"
printf '  - %s\n' "${labels[@]}"

if [ -z "$msg" ]; then
  if [ ${#files[@]} -eq 1 ]; then
    f=${files[0]}
    ver=${labels[0]##*(}; ver=${ver%)}
    msg="Update $(basename "$f" .user.js) to $ver"
  else
    msg="Update userscripts: $(printf '%s, ' "${labels[@]}" | sed 's/, $//')"
  fi
fi
echo "커밋 메시지: $msg"

if [ $dry -eq 1 ]; then
  echo "(dry-run: 커밋/푸시하지 않음)"
  exit 0
fi

git add -- "${files[@]}"
if git diff --cached --quiet; then
  echo "스테이징된 변경이 없어 커밋을 건너뜁니다."
else
  git commit -m "$msg" -- "${files[@]}"
fi

git push origin "$branch"
echo "배포 완료."
