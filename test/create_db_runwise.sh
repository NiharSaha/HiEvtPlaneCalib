#!/bin/bash

# Ensure we are in the CMSSW environment
if [ -z "$CMSSW_BASE" ]; then
    echo "ERROR: CMSSW environment not set. Please run cmsenv first."
    exit 1
fi

# ===================== USER SETTINGS (edit these) =====================
# Input: EOS folder with the EPCalib output (contains output/ep_<run>.root and Rescor_<run>/),
INPUT_BASE=${INPUT_BASE:-/eos/cms/store/group/phys_heavyions/nsaha/GO2026/EP2025_Dec16_v1}
# Same runs as EPCalib/submit_epcalib_runwise_data_condor.sh
RUNS=(399710 399937 399942 400002 400059 400064 400125 400165 400177 400192 400243 400295 400323 400332 400339 400353 400357 400387 400391 400414)
DB_NAME=${DB_NAME:-HeavyIonRPRcd_PbPb2025_Runwise.db}
DB_TAG="HeavyIonRPRcd"
# =======================================================================

if [ ${#RUNS[@]} -eq 0 ]; then
    echo "FATAL ERROR: RUNS is empty. Fill in the run list first."
    exit 1
fi
FIRST_RUN=${RUNS[0]}

# Remove the old database if it exists so we start completely fresh
rm -f ${DB_NAME}

echo "================================================="
echo "Building SQLite Database: ${DB_NAME}"
echo "================================================="

# --- Catch-all IOV from Run 1 using the first calibrated run ---
echo "Creating Catch-All IOV for Run: 1 (Using ${FIRST_RUN} data) ..."
INFILE_FIRST="${INPUT_BASE}/output/ep_${FIRST_RUN}.root"
RESCOR_FIRST="${INPUT_BASE}/Rescor_${FIRST_RUN}"

if [ -f "$INFILE_FIRST" ]; then
    cmsRun moveflatparamstodb_cfg.py \
        outputFile=${DB_NAME} \
        outtag=${DB_TAG} \
        begin=1 \
        end=$((FIRST_RUN - 1)) \
        infile=${INFILE_FIRST} \
        rescorloc=${RESCOR_FIRST}
else
    echo "FATAL ERROR: First run file not found. Cannot create Run 1 IOV."
    exit 1
fi
# ------------------------------------------------------

for RUN in "${RUNS[@]}"; do
    echo "Appending IOV for Run: ${RUN} ..."
    
    INFILE="${INPUT_BASE}/output/ep_${RUN}.root"
    RESCOR="${INPUT_BASE}/Rescor_${RUN}"
    
    # Check if the jobs actually produced the files
    if [ ! -f "$INFILE" ]; then
        echo "WARNING: $INFILE not found! Skipping run $RUN."
        continue
    fi

    
    # Run the CMSSW configuration to append the payload
    cmsRun moveflatparamstodb_cfg.py \
        outputFile=${DB_NAME} \
        outtag=${DB_TAG} \
        begin=${RUN} \
        end=${RUN} \
        infile=${INFILE} \
        rescorloc=${RESCOR}
done

echo "================================================="
echo "Database creation complete!"
echo "================================================="
