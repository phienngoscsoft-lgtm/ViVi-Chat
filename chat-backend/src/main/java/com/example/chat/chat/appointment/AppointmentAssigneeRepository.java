package com.example.chat.chat.appointment;

import org.springframework.data.jpa.repository.JpaRepository;
import org.springframework.stereotype.Repository;
import java.util.List;

@Repository
public interface AppointmentAssigneeRepository extends JpaRepository<AppointmentAssigneeEntity, AppointmentAssigneeEntity.Key> {
    List<AppointmentAssigneeEntity> findByAppointmentId(String appointmentId);
    void deleteByAppointmentId(String appointmentId);
}
