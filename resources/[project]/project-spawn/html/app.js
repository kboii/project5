'use strict';

const spawnScreen = document.getElementById('spawn-screen');
const locationList = document.getElementById('location-list');

window.addEventListener('message', function(e) {
    const d = e.data;
    if (d.type === 'show') {
        document.getElementById('char-name-label').textContent = d.charName || '';
        renderLocations(d.locations || []);
        spawnScreen.classList.remove('hidden');
    } else if (d.type === 'hide') {
        spawnScreen.classList.add('hidden');
    }
});

function renderLocations(locations) {
    locationList.innerHTML = '';
    locations.forEach(loc => {
        const card = document.createElement('div');
        card.className = 'loc-card';
        card.innerHTML = `
            <div class="loc-info">
                <div class="loc-name">${loc.name}</div>
                <div class="loc-desc">${loc.desc}</div>
            </div>
            <div class="loc-arrow">›</div>`;
        card.addEventListener('click', () => {
            fetch('https://project-spawn/spawn', {
                method: 'POST',
                headers: { 'Content-Type': 'application/json' },
                body: JSON.stringify({ locationId: loc.id }),
            }).catch(() => {});
        });
        locationList.appendChild(card);
    });
}
