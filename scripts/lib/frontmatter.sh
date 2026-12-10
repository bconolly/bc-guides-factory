fm() { awk -v k="$2" 'NR==1&&$0!="---"{exit} NR>1&&$0=="---"{exit} NR>1&&index($0,k":")==1{sub(k": *","");print;exit}' "$1"; }
agent_tools() { fm "$1" tools | tr ',' '\n' | sed 's/^ *//;s/ *$//'; }
