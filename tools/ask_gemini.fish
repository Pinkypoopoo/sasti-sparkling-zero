#!/usr/bin/env fish
# Ask the Gemini worker a question. It only reads: no edits, no git.
#   fish tools/ask_gemini.fish "prompt" [file ...]
# Files are copied into a scratch folder: text goes into the prompt, images and PDFs
# are attached with @name. The answer is saved to ai_out/gemini_<timestamp>.md
# (git-ignored) and the path is printed.
if test (count $argv) -lt 1
    echo "usage: fish tools/ask_gemini.fish \"prompt\" [file ...]"
    exit 2
end
if not command -q gemini
    echo "gemini is not installed (npm install -g @google/gemini-cli)"
    exit 1
end

set repo (realpath (dirname (status filename))/..)
mkdir -p $repo/ai_out
set out $repo/ai_out/gemini_(date +%Y%m%d_%H%M%S).md

set scratch (mktemp -d)
set body $scratch/prompt.txt
echo "You are a read-only helper. Do not edit or create files, do not run commands or git. Answer in plain Markdown only." >$body
echo >>$body
echo $argv[1] >>$body

set n 0
for f in $argv[2..-1]
    if not test -f $f
        echo "no such file: $f"
        rm -rf $scratch
        exit 2
    end
    set n (math $n + 1)
    set ext (string lower -- (path extension $f))
    set copy $scratch/file$n$ext
    cp $f $copy
    switch $ext
        case .png .jpg .jpeg .webp .gif .pdf
            printf "\nAttached file %s: @%s\n" (basename $f) (basename $copy) >>$body
        case '*'
            printf "\n--- %s ---\n" (basename $f) >>$body
            cat $f >>$body
    end
end

# Run from the scratch folder so the worker sees only what was handed to it.
begin
    cd $scratch
    # The scratch folder holds only the files handed over, so trusting it is safe.
    env GEMINI_CLI_TRUST_WORKSPACE=true gemini --approval-mode plan -p (cat $body | string collect) >$out 2>$scratch/err.txt
end
set code $status
if test $code -ne 0; or not test -s $out
    echo "gemini failed (exit $code). Not logged in yet? Run 'gemini' once and finish the browser login."
    head -5 $scratch/err.txt
    head -3 $out
    rm -rf $scratch
    exit 1
end
rm -rf $scratch
echo $out
