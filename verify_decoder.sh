#!/bin/bash

GEN_DIR="test_cases"
GENERATOR_PY="generate_test_cases.py"
VERIFY_PY="tester.py"
TEMP_DIR="temp_dir"            

if [ ! -d "$GEN_DIR" ]; then
    if [ ! -f "$GENERATOR_PY" ]; then
        exit 1
    fi
    python3 "$GENERATOR_PY" || { exit 1; }
else
    echo "Test cases directory is already available!"
    echo ""
fi

echo "======= Simulating Viterbi Decoder ======="
make clean > /dev/null
TEST_DIRS=($(find "$GEN_DIR" -mindepth 1 -maxdepth 1 -type d | sort))
TOTAL=${#TEST_DIRS[@]}
COUNT=0
FAILS=0

echo "Number of test cases to simulate: $TOTAL"

for DIR in "${TEST_DIRS[@]}"; do
    COUNT=$((COUNT + 1))
    NAME=$(basename "$DIR")
    echo ""
    echo "Test Case ($COUNT/$TOTAL): $NAME"
    [ -d "$TEMP_DIR" ] && rm -rf "$TEMP_DIR"
    mkdir "$TEMP_DIR"
    cp "$DIR"/* "$TEMP_DIR/"
    [ -f "$DIR/output.dat" ] && rm "$DIR/output.dat"

    make b_sim
    STATUS=$?
    if [ $STATUS -ne 0 ]; then
        FAILS=$((FAILS + 1))
        rm -rf "$TEMP_DIR"
        continue
    fi

    if [ ! -f "$TEMP_DIR/output.dat" ]; then
        FAILS=$((FAILS + 1))
        rm -rf "$TEMP_DIR"
        continue
    fi
    
    cp "$TEMP_DIR/output.dat" "$DIR/output.dat"
    rm -rf "$TEMP_DIR"
done

echo ""
if [ $FAILS -eq 0 ]; then
    echo "All $TOTAL test cases simulated successfully!"
else
    echo "$FAILS test cases failed during simulation."
fi

echo ""
echo "======= Verification of Outputs ======="

if [ ! -f "$VERIFY_PY" ]; then
    exit 1
fi

python3 "$VERIFY_PY"

