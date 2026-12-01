#!/bin/zsh
S=/private/tmp/claude-501/-Users-krishnasathvikmantripragada-iOS-apps-as-told/16b31ed8-d14f-4a07-898f-3f0fc8ae624b/scratchpad; DD=$1; OUT=$2
MAX=20C289A8-F8D3-4C85-B647-59E766149A8B; SE=15892DC2-A7EA-43A4-872D-5AC3129481F8
( $S/capture5.sh $DD $OUT $MAX max light 0 > $OUT-max-light.log
  $S/capture5.sh $DD $OUT $MAX max dark 0 > $OUT-max-dark.log
  $S/capture5.sh $DD $OUT $MAX max light 1 > $OUT-max-ax.log ) &
( $S/capture5.sh $DD $OUT $SE se light 0 > $OUT-se-light.log
  $S/capture5.sh $DD $OUT $SE se dark 0 > $OUT-se-dark.log
  $S/capture5.sh $DD $OUT $SE se light 1 > $OUT-se-ax.log ) &
wait
