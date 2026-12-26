from datetime import datetime, timezone

from tidepool.predict import Predictor
from tidepool.stations import Constituent, Station

M2 = Constituent("M2", 1.0, 0.0, 28.984104)


def test_two_highs_a_day():
    station = Station("9414290", "San Francisco", 0.0, (M2,))
    day = datetime(2024, 5, 1, tzinfo=timezone.utc)
    assert len(list(Predictor(station).turns(day))) in (3, 4)
