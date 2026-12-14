#include "../MersadDevice/ClockProtocol.h"
#include <cassert>
#include <iostream>
#include <vector>

int main() {
  const std::string request = "{\"cmd\":\"sync\",\"nonce\":\"1796047000123\"}\n";
  for (size_t fragmentSize = 1; fragmentSize <= 180; ++fragmentSize) {
    CommandFramer framer;
    std::vector<std::string> nonces;
    auto consume = [&](const std::string& line) {
      char nonce[41] = {};
      if (clockNonce(line, nonce, sizeof(nonce))) nonces.emplace_back(nonce);
    };
    for (size_t i = 0; i < request.size(); i += fragmentSize) framer.feed(request.substr(i, fragmentSize), consume);
    assert(nonces.size() == 1 && nonces[0] == "1796047000123");
    framer.feed(std::string(256, 'x') + "\n" + request + request, consume);
    assert(nonces.size() == 3);
    framer.feed("{\"cmd\":\"sync\",\"nonce\":\"partial", consume);
    framer.reset(); // A reconnect must discard a partial prior peer message.
    framer.feed(request, consume);
    assert(nonces.size() == 4);
  }
  char nonce[41] = {};
  assert(!clockNonce("{\"cmd\":\"erase\",\"nonce\":\"a\"}", nonce, sizeof(nonce)));
  assert(!clockNonce("{\"cmd\":\"sync\",\"nonce\":\"\"}", nonce, sizeof(nonce)));
  assert(!clockNonce("{\"cmd\":\"sync\",\"nonce\":\"a\\\"b\"}", nonce, sizeof(nonce)));
  assert(!clockNonce("{\"cmd\":\"sync\",\"nonce\":\"" + std::string(41, 'a') + "\"}", nonce, sizeof(nonce)));
  assert(!clockNonce("xxx\"cmd\":\"sync\",\"nonce\":\"a\"", nonce, sizeof(nonce)));
  assert(clockNonce("{ \"nonce\" : \"a-Z_10\", \"cmd\" : \"sync\" }", nonce, sizeof(nonce)));
  std::cout << "PASS: all fragment sizes1..180, overflow recovery, reconnect reset, nonce validation\n";
}
