import unittest

from worker.handler import calculate_sentiment


class SentimentTests(unittest.TestCase):
    def test_supported_scores(self):
        expected = {
            1: "Needs Attention",
            2: "Needs Attention",
            3: "Neutral",
            4: "Positive",
            5: "Positive",
        }
        for score, sentiment in expected.items():
            with self.subTest(score=score):
                self.assertEqual(calculate_sentiment(score), sentiment)
