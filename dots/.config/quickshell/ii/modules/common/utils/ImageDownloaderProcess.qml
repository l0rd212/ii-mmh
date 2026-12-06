import QtQuick
import Quickshell
import Quickshell.Io
import qs.modules.common
import qs.modules.common.functions

Process {
    id: root

    signal done(string path, int width, int height);
    required property string filePath;
    required property string sourceUrl;
    property string downloadUserAgent: Config.options?.networking.userAgent ?? ""
    property string referer: ""

    function processFilePath() {
        return StringUtils.shellSingleQuoteEscape(FileUtils.trimFileProtocol(filePath));
    }

    function processSourceUrl() {
        return StringUtils.shellSingleQuoteEscape(sourceUrl);
    }

    function curlRefererArg() {
        if (!referer) return "";
        return ` -e '${StringUtils.shellSingleQuoteEscape(referer)}'`;
    }

    function curlUserAgentArg() {
        if (!downloadUserAgent) return "";
        return ` -H 'User-Agent: ${StringUtils.shellSingleQuoteEscape(downloadUserAgent)}'`;
    }

    running: true
    // 1. un fichier en cache qui n'est pas une image est supprimé
    // 2. -f : pas d'écriture sur erreur HTTP ; écriture dans .part
    // 3. le .part n'est validé (mv) que si son type MIME est image/*
    // 4. `file -b` : sortie sans le chemin, donc le regex ne peut pas matcher dedans
    command: ["bash", "-c",
        `f='${processFilePath()}'; u='${processSourceUrl()}'; mkdir -p "$(dirname "$f")"; `
        + `if [ -s "$f" ] && ! file -b --mime-type "$f" | grep -q '^image/'; then rm -f "$f"; fi; `
        + `if [ ! -s "$f" ]; then `
        + `curl -fsSL${curlUserAgentArg()}${curlRefererArg()} "$u" -o "$f.part" `
        + `&& file -b --mime-type "$f.part" | grep -q '^image/' `
        + `&& mv "$f.part" "$f" || { rm -f "$f.part"; exit 1; }; fi; `
        + `file -b "$f"`
    ]
    stdout: StdioCollector {
        id: imageSizeOutputCollector
        onStreamFinished: {
            const output = imageSizeOutputCollector.text.trim();
            if (output.length === 0) return; // échec ou non-image : pas de done
            const match = output.match(/(\d+)\s*x\s*(\d+)/);
            // AVIF et certains formats n'exposent pas de dimensions : on émet quand même avec 0
            root.done(root.filePath, match ? Number(match[1]) : 0, match ? Number(match[2]) : 0);
        }
    }
}
