// Needs the C++ standard library (Visual Studio).
#include <map>       // unused
#include <stdexcept> // unused, but provides std::string indirectly (MSVC)
#include <vector>

int main()
{
    std::vector<int> values{1, 2, 3};
    std::string text = "abc";
    return static_cast<int>(values.size() + text.size());
}
