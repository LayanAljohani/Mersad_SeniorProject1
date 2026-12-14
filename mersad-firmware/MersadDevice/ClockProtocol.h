#pragma once
#include <ctype.h>
#include <cstring>
#include <string>

// Pure protocol helpers shared by the firmware and the host-side framing test.
static bool commandString(const std::string& input, const char* key, char* value, size_t capacity) {
  const std::string pattern = std::string("\"") + key + "\"";
  size_t i = input.find(pattern);
  if (i == std::string::npos) return false;
  i += pattern.size();
  while (i < input.size() && isspace(static_cast<unsigned char>(input[i]))) ++i;
  if (i >= input.size() || input[i++] != ':') return false;
  while (i < input.size() && isspace(static_cast<unsigned char>(input[i]))) ++i;
  if (i >= input.size() || input[i++] != '"') return false;
  size_t n = 0;
  for (; i < input.size() && input[i] != '"'; ++i) {
    const unsigned char c = input[i];
    if (c < 32 || c >= 127 || c == '\\' || n + 1 >= capacity) return false;
    value[n++] = c;
  }
  if (i >= input.size()) return false;
  value[n] = 0;
  return true;
}

static bool clockNonce(const std::string& input, char* nonce, size_t capacity) {
  const size_t first = input.find_first_not_of(" \t\r\n");
  const size_t last = input.find_last_not_of(" \t\r\n");
  if (first == std::string::npos || input[first] != '{' || input[last] != '}') return false;
  char command[12] = {};
  if (!commandString(input, "cmd", command, sizeof(command)) || strcmp(command, "sync") != 0 ||
      !commandString(input, "nonce", nonce, capacity) || nonce[0] == 0) return false;
  for (size_t i = 0; nonce[i]; ++i) {
    const unsigned char c = nonce[i];
    if (!isalnum(c) && c != '-' && c != '_') return false;
  }
  return true;
}

class CommandFramer {
  std::string buffer;
  bool discarding = false;
public:
  void reset() { buffer.clear(); discarding = false; }
  template <class Callback> void feed(const std::string& fragment, Callback callback) {
    for (char c : fragment) {
      if (c == '\n') {
        if (!discarding && !buffer.empty()) callback(buffer);
        reset();
      } else if (c != '\r' && !discarding) {
        if (buffer.size() >= 255) { buffer.clear(); discarding = true; }
        else buffer.push_back(c);
      }
    }
  }
};
