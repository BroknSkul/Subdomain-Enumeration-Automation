#!/bin/bash

# =====================================================
#  Subdomain Enumeration Automation (Web-Optimized)
#  Using httpx-toolkit
# =====================================================

TARGET=$1

if [ -z "$TARGET" ]; then
    echo "Usage: $0 <domain>"
    exit 1
fi

# ---- Dynamic Paths: Create the folder right where the script is located ----
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
WORKDIR="$SCRIPT_DIR/$TARGET"

SUBLIST3R=$(command -v sublist3r || echo ~/tools/Sublist3r/sublist3r.py)
WORDLIST="/home/abhijit/Desktop/gittools/n0kovo_subdomains/n0kovo_subdomains_huge.txt"
THREADS=50

DOMAIN_FILE="$WORKDIR/domain.txt"
ALIVE_FILE="$WORKDIR/alive.txt"
TAKEOVER_FILE="$WORKDIR/takeover.txt"

# Create the clean target folder
mkdir -p "$WORKDIR"
> "$DOMAIN_FILE"
> "$ALIVE_FILE"
> "$TAKEOVER_FILE"

echo "[+]------ Starting Subdomain Enumeration for $TARGET ------[+]"
echo "[+] Results will be saved inside: $WORKDIR"

# ---- Sublist3r, Assetfinder, Amass -- run in parallel ----
TMP_SUBLIST3R="$WORKDIR/.sublist3r_out.txt"
TMP_ASSETFINDER="$WORKDIR/.assetfinder_out.txt"
TMP_AMASS_PASSIVE="$WORKDIR/.amass_passive_out.txt"
TMP_AMASS_BRUTE="$WORKDIR/.amass_brute_out.txt"

echo "[+] Launching initial background harvesting tools... [+]"

# Run Sublist3r and show count when done
( "$SUBLIST3R" -d "$TARGET" -v -o "$TMP_SUBLIST3R" >/dev/null 2>&1 && echo "[✓] Sublist3r completed! Found $(wc -l < "$TMP_SUBLIST3R" 2>/dev/null | tr -d ' ') subdomains" ) &
PID_SUBLIST3R=$!

# Run Assetfinder and show count when done
( assetfinder --subs-only "$TARGET" > "$TMP_ASSETFINDER" 2>/dev/null && echo "[✓] Assetfinder completed! Found $(wc -l < "$TMP_ASSETFINDER" 2>/dev/null | tr -d ' ') subdomains" ) &
PID_ASSETFINDER=$!

# Run Amass Passive and show count when done
( amass enum --passive -d "$TARGET" -dir "$WORKDIR/.amass_passive_db" > "$TMP_AMASS_PASSIVE" 2>/dev/null && echo "[✓] Amass Passive completed! Found $(wc -l < "$TMP_AMASS_PASSIVE" 2>/dev/null | tr -d ' ') subdomains" ) &
PID_AMASS_PASSIVE=$!

# Run Amass Brute and show count when done
( amass enum -brute -d "$TARGET" -v -dir "$WORKDIR/.amass_brute_db" > "$TMP_AMASS_BRUTE" 2>/dev/null && echo "[✓] Amass BruteForce completed! Found $(wc -l < "$TMP_AMASS_BRUTE" 2>/dev/null | tr -d ' ') subdomains" ) &
PID_AMASS_BRUTE=$!

# Wait for initial harvesters to completely finish
wait "$PID_SUBLIST3R" "$PID_ASSETFINDER" "$PID_AMASS_PASSIVE" "$PID_AMASS_BRUTE" 2>/dev/null
echo "[+] All initial harvesting tools have completed. Processing data... [+]"

# Merge initial outputs into domain.txt while sanitizing text formatting bugs (\r)
for f in "$TMP_SUBLIST3R" "$TMP_ASSETFINDER" "$TMP_AMASS_PASSIVE" "$TMP_AMASS_BRUTE"; do
    [ -f "$f" ] && cat "$f" | tr -d '\r' >> "$DOMAIN_FILE"
done
rm -f "$TMP_SUBLIST3R" "$TMP_ASSETFINDER" "$TMP_AMASS_PASSIVE" "$TMP_AMASS_BRUTE"
rm -rf "$WORKDIR/.amass_passive_db" "$WORKDIR/.amass_brute_db"

# Clean initial list
sort -u "$DOMAIN_FILE" -o "$DOMAIN_FILE"

# ---- Checking for alive web domains - USING httpx-toolkit ----
echo "[+] Probing discovered domains for active HTTP/HTTPS servers.. [+]"
if [ -s "$DOMAIN_FILE" ]; then
    cat "$DOMAIN_FILE" | tr -d '\r' | httpx-toolkit -silent -threads "$THREADS" -follow-redirects -o "$ALIVE_FILE" 2>/dev/null
    
    if [ -s "$ALIVE_FILE" ]; then
        echo "[✓] Found $(wc -l < "$ALIVE_FILE" | tr -d ' ') alive hosts"
    else
        echo "[!] No alive hosts found during initial probe"
    fi
fi

# ---- Starting Bruteforce Subdomains (via wordlist) ----
echo "[+] Starting Wordlist Bruteforce Subdomains [+]"
if [ -f "$WORDLIST" ]; then
    sed "s/\$/.${TARGET}/" "$WORDLIST" | tr -d '\r' > "$WORKDIR/.bf_candidates.txt"
    
    httpx-toolkit -l "$WORKDIR/.bf_candidates.txt" -silent -threads "$THREADS" -follow-redirects -o "$WORKDIR/.bf_alive.txt" 2>/dev/null
    
    cat "$WORKDIR/.bf_candidates.txt" >> "$DOMAIN_FILE"
    if [ -s "$WORKDIR/.bf_alive.txt" ]; then
        cat "$WORKDIR/.bf_alive.txt" >> "$ALIVE_FILE"
        echo "[✓] Found $(wc -l < "$WORKDIR/.bf_alive.txt" | tr -d ' ') new alive hosts from wordlist."
    fi
    rm -f "$WORKDIR/.bf_candidates.txt" "$WORKDIR/.bf_alive.txt"
    echo "[✓] Wordlist bruteforcing complete."
else
    echo "    [!] Wordlist not found at $WORDLIST, skipping [!]"
fi

# ---- Checking for Sub-Subdomains ----
echo "[+] Checking for Sub-Subdomains (Deep Layer Mapping) [+]"
if [ -f "$WORDLIST" ] && [ -s "$ALIVE_FILE" ]; then
    sed -E 's|https?://([^/]+).*|\1|' "$ALIVE_FILE" | tr -d '\r' | sort -u > "$WORKDIR/.clean_alive.txt"
    
    > "$WORKDIR/.subsub_candidates.txt"
    while read -r sub; do
        [ -z "$sub" ] && continue
        sed "s/\$/.${sub}/" "$WORDLIST" >> "$WORKDIR/.subsub_candidates.txt"
    done < "$WORKDIR/.clean_alive.txt"
    
    if [ -s "$WORKDIR/.subsub_candidates.txt" ]; then
        cat "$WORKDIR/.subsub_candidates.txt" | tr -d '\r' > "$WORKDIR/.subsub_candidates_clean.txt"
        httpx-toolkit -l "$WORKDIR/.subsub_candidates_clean.txt" -silent -threads "$THREADS" -follow-redirects -o "$WORKDIR/.subsub_alive.txt" 2>/dev/null
        
        cat "$WORKDIR/.subsub_candidates_clean.txt" >> "$DOMAIN_FILE"
        if [ -s "$WORKDIR/.subsub_alive.txt" ]; then
            cat "$WORKDIR/.subsub_alive.txt" >> "$ALIVE_FILE"
            echo "[✓] Found $(wc -l < "$WORKDIR/.subsub_alive.txt" | tr -d ' ') new sub-subdomains alive."
        fi
        rm -f "$WORKDIR/.subsub_alive.txt" "$WORKDIR/.subsub_candidates_clean.txt"
    fi
    rm -f "$WORKDIR/.subsub_candidates.txt" "$WORKDIR/.clean_alive.txt"
    echo "[✓] Sub-subdomain checking complete."
fi

# ---- Final Cleanups ----
echo "[+] Finalizing and cleaning duplicate entries... [+]"
sed -i -E 's|https?://||' "$DOMAIN_FILE" 2>/dev/null
sort -u "$DOMAIN_FILE" -o "$DOMAIN_FILE"
sort -u "$ALIVE_FILE" -o "$ALIVE_FILE" 2>/dev/null

# ---- Checking for Subdomains Takeover ----
echo "[+] Checking for Subdomains Takeover vulnerabilities... [+]"
TAKEOVER_FINGERPRINTS=(
    "s3.amazonaws.com|NoSuchBucket"
    "github.io|There isn't a GitHub Pages site here"
    "herokuapp.com|No such app"
    "azurewebsites.net|404 Web Site not found"
    "shopify.com|Sorry, this shop is currently unavailable"
    "fastly.net|Fastly error: unknown domain"
    "zendesk.com|Help Center Closed"
    "wordpress.com|Do you want to register"
)

if [ -s "$ALIVE_FILE" ]; then
    sed -E 's|https?://([^/]+).*|\1|' "$ALIVE_FILE" 2>/dev/null | tr -d '\r' | sort -u > "$WORKDIR/.takeover_targets.txt"
    
    while read -r sub; do
        [ -z "$sub" ] && continue
        cname=$(dig +short CNAME "$sub" 2>/dev/null)
        [ -z "$cname" ] && continue
        for fp in "${TAKEOVER_FINGERPRINTS[@]}"; do
            service="${fp%%|*}"
            signature="${fp##*|}"
            if echo "$cname" | grep -qi "$service"; then
                body=$(curl -s --max-time 5 "http://$sub" 2>/dev/null)
                if echo "$body" | grep -qi "$signature"; then
                    echo "$sub -> $cname [POSSIBLE TAKEOVER: $service]" >> "$TAKEOVER_FILE"
                fi
            fi
        done
    done < "$WORKDIR/.takeover_targets.txt"
    rm -f "$WORKDIR/.takeover_targets.txt"
    echo "[✓] Takeover tracking complete."
else
    echo "[!] No alive hosts to check for takeover."
fi

echo "[+] Scan complete! [-]"
echo "All Targets Map : $DOMAIN_FILE ($(wc -l < "$DOMAIN_FILE" 2>/dev/null | tr -d ' ' || echo "0") records)"
echo "Live Web Targets: $ALIVE_FILE ($(wc -l < "$ALIVE_FILE" 2>/dev/null | tr -d ' ' || echo "0") active servers)"
