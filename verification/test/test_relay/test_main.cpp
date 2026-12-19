#include <unity.h>
#define main regression_main
#include "../../../RelayNode/test/host/test_state_reporter.cpp"
#undef main

void setUp(void) {}
void tearDown(void) {}
static void test_relay_regression(void) { TEST_ASSERT_EQUAL_INT(0, regression_main()); }
int main(void) {
    UNITY_BEGIN();
    RUN_TEST(test_relay_regression);
    return UNITY_END();
}
