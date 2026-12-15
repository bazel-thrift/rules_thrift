package thrift

import (
	"bufio"
	"bytes"
	"os"
	"regexp"
	"strings"
)

type fileInfo struct {
	includes    []string
	cppIncludes []string
	markers     map[string]string
}

var (
	blockCommentRe = regexp.MustCompile(`(?s)/\*.*?\*/`)
	includeRe      = regexp.MustCompile(`^\s*include\s+"([^"]+)"`)
	cppIncludeRe   = regexp.MustCompile(`^\s*cpp_include\s+"([^"]+)"`)
	markerRe       = regexp.MustCompile(`^\s*//\s*([A-Za-z_][A-Za-z0-9_]*)[:=](.*)$`)
)

func readFileInfo(path string) (fileInfo, error) {
	content, err := os.ReadFile(path)
	if err != nil {
		return fileInfo{}, err
	}
	return parseFileInfo(content), nil
}

func parseFileInfo(content []byte) fileInfo {
	info := fileInfo{markers: map[string]string{}}
	content = blockCommentRe.ReplaceAllFunc(content, func(comment []byte) []byte {
		return bytes.Repeat([]byte("\n"), bytes.Count(comment, []byte("\n")))
	})
	scanner := bufio.NewScanner(bytes.NewReader(content))
	scanner.Buffer(make([]byte, 0, 64*1024), 16*1024*1024)
	for scanner.Scan() {
		line := scanner.Text()
		if m := includeRe.FindStringSubmatch(line); m != nil {
			info.includes = append(info.includes, m[1])
		} else if m := cppIncludeRe.FindStringSubmatch(line); m != nil {
			info.cppIncludes = append(info.cppIncludes, m[1])
		} else if m := markerRe.FindStringSubmatch(line); m != nil {
			if _, seen := info.markers[m[1]]; !seen {
				info.markers[m[1]] = strings.TrimSpace(m[2])
			}
		}
	}
	return info
}
